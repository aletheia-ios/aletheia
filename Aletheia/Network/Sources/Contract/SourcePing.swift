//
//  SourcePing.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation

enum PingStatus: Sendable, Equatable {
    case healthy
    case slow
    case down(Reason)

    enum Reason: Sendable, Equatable {
        case timedOut
        case offline
        case unreachable
        case challenged
        case status(Int)

        init(_ error: Error) {
            switch error {
            case is CancellationError, NetworkError.timeout: self = .timedOut
            case NetworkError.offline: self = .offline
            case NetworkError.badResponse(let status, _): self = .status(status)
            default: self = .unreachable
            }
        }
    }
}

struct PingResult: Sendable {
    let status: PingStatus
    let latency: Duration?
}

extension SourceService {
    func pingURL() async -> URL { descriptor.pingURL ?? descriptor.baseURL }

    func ping(using network: NetworkConfiguration) async -> PingResult {
        let result = await probe(using: network)
        #if DEBUG
            return DemoSources.reachable(result, replaying: DemoStore.shared?.mode == .replay)
        #else
            return result
        #endif
    }

    private func probe(using network: NetworkConfiguration) async -> PingResult {
        let clock = ContinuousClock()
        let start = clock.now

        var request = URLRequest(url: await pingURL())

        for (key, value) in descriptor.manifestHeaders(for: .ping) {
            request.setValue(value, forHTTPHeaderField: key)
        }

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
                if response.value(forHTTPHeaderField: "cf-mitigated")?.lowercased() == "challenge" {
                    return PingResult(status: .down(.challenged), latency: nil)
                }

                return PingResult(status: .down(.status(response.statusCode)), latency: nil)
            }
            let status: PingStatus = elapsed < .milliseconds(500) ? .healthy : .slow
            return PingResult(status: status, latency: elapsed)
        } catch {
            return PingResult(status: .down(.init(error)), latency: nil)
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
