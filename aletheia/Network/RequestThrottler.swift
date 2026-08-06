//
//  RequestThrottler.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

actor RequestThrottler {
    private let maxConcurrent: Int
    private let staggerDelay: Duration
    private let timeout: Duration

    private var activeCount: Int = 0
    private var waitingTasks: [CheckedContinuation<Void, Never>] = []

    static let shared = RequestThrottler(
        maxConcurrent: 5,
        staggerDelay: .milliseconds(500),
        timeout: .seconds(3)
    )

    init(maxConcurrent: Int, staggerDelay: Duration, timeout: Duration = .seconds(12)) {
        self.maxConcurrent = maxConcurrent
        self.staggerDelay = staggerDelay
        self.timeout = timeout
    }

    func execute<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        await waitForSlot()

        try Task.checkCancellation()

        do {
            try await Task.sleep(for: staggerDelay)
        } catch {
            releaseSlot()
            throw error
        }

        do {
            try Task.checkCancellation()
        } catch {
            releaseSlot()
            throw error
        }

        defer {
            releaseSlot()
        }

        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }

            group.addTask {
                try await Task.sleep(for: self.timeout)
                throw NetworkError.timeout
            }

            guard let result = try await group.next() else {
                throw NetworkError.timeout
            }

            group.cancelAll()

            return result
        }
    }

    private func waitForSlot() async {
        guard activeCount >= maxConcurrent else {
            activeCount += 1
            return
        }

        await withCheckedContinuation { continuation in
            waitingTasks.append(continuation)
        }

        activeCount += 1
    }

    private func releaseSlot() {
        activeCount -= 1

        if !waitingTasks.isEmpty {
            let next = waitingTasks.removeFirst()
            next.resume()
        }
    }
}
