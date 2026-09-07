//
//  SourcePing.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation

enum PingStatus: Sendable {
    case healthy
    case slow
    case down
}

struct PingResult: Sendable {
    let status: PingStatus
    let latency: Duration?
}

extension SourceService {
    func pingURL() async -> URL { descriptor.pingURL ?? descriptor.baseURL }

    func ping(using network: NetworkConfiguration) async -> PingResult {
        let clock = ContinuousClock()
        let start = clock.now

        var request = URLRequest(url: await pingURL())
        if capabilities.contains(.authentication),
            let authenticating = self as? any AuthenticatingSource,
            let credential = await authenticating.requester.peek(slug: descriptor.slug)
        {
            credential.apply(to: &request)
        }

        let outgoing = request

        do {
            let response = try await withDeadline(Constants.Network.pingTimeout) {
                try await network.send(outgoing).1
            }
            let elapsed = clock.now - start

            guard (200..<300).contains(response.statusCode) else {
                return PingResult(status: .down, latency: nil)
            }
            let status: PingStatus = elapsed < .milliseconds(500) ? .healthy : .slow
            return PingResult(status: status, latency: elapsed)
        } catch {
            return PingResult(status: .down, latency: nil)
        }
    }
}

private func withDeadline<Value: Sendable>(
    _ limit: Duration,
    _ work: @escaping @Sendable () async throws -> Value
) async throws -> Value {
    try await withThrowingTaskGroup(of: Value.self) { group in
        group.addTask { try await work() }
        group.addTask {
            try await Task.sleep(for: limit)
            throw CancellationError()
        }

        let first = try await group.next()!
        group.cancelAll()
        return first
    }
}

extension Duration {
    var milliseconds: Int {
        let (seconds, attoseconds) = components
        return Int(Double(seconds) * 1000 + Double(attoseconds) * 1e-15)
    }
}
