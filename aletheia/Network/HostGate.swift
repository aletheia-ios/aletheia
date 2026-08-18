//
//  HostGate.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation

actor HostGate {
    private let limit: Int
    private let overrides: [String: Int]
    private let log: AppLog
    private var active: [String: Int] = [:]
    private var waiting: [String: [Waiter]] = [:]
    private var granted: Set<UUID> = []

    init(
        limit: Int = Constants.Network.requestsPerHost,
        overrides: [String: Int] = Constants.Network.requestsPerHostOverrides,
        log: AppLog = .shared
    ) {
        self.limit = limit
        self.overrides = overrides
        self.log = log
    }

    private func limit(for host: String) -> Int {
        overrides[host] ?? limit
    }

    private struct Waiter {
        let id: UUID
        let continuation: CheckedContinuation<Void, Never>
    }

    func execute<T: Sendable>(
        host: String?,
        _ operation: @Sendable () async throws -> T
    ) async throws -> T {
        guard let host, !host.isEmpty else {
            return try await operation()
        }

        guard await acquire(host) else { throw CancellationError() }
        defer { release(host) }

        return try await operation()
    }

    private func acquire(_ host: String) async -> Bool {
        let count = active[host] ?? 0
        if count < limit(for: host) {
            active[host] = count + 1
            return true
        }

        let id = UUID()

        let queued = Date.now
        let depth = (waiting[host]?.count ?? 0) + 1
        let watchdog = Task { [log] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            log.log(
                "waiting on \(host) for 5s+ - \(depth) deep, \(self.limit(for: host)) slot(s)",
                level: .warning,
                category: "network"
            )
        }
        defer {
            watchdog.cancel()
            let held = Date.now.timeIntervalSince(queued)
            if held >= 5 {
                log.log(
                    "released onto \(host) after \(Int(held))s", level: .warning,
                    category: "network")
            }
        }

        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume()
                    return
                }
                waiting[host, default: []].append(Waiter(id: id, continuation: continuation))
            }
        } onCancel: {
            Task { await self.abandon(id, host: host) }
        }

        let holdsSlot = granted.remove(id) != nil

        if Task.isCancelled {
            if holdsSlot { release(host) }
            return false
        }
        return holdsSlot
    }

    private func release(_ host: String) {
        if var queue = waiting[host], !queue.isEmpty {
            let next = queue.removeFirst()
            waiting[host] = queue.isEmpty ? nil : queue
            granted.insert(next.id)
            next.continuation.resume()
            return
        }

        let count = (active[host] ?? 1) - 1
        active[host] = count > 0 ? count : nil
    }

    private func abandon(_ id: UUID, host: String) {
        guard var queue = waiting[host], let index = queue.firstIndex(where: { $0.id == id }) else {
            return
        }
        let waiter = queue.remove(at: index)
        waiting[host] = queue.isEmpty ? nil : queue
        waiter.continuation.resume()
    }
}
