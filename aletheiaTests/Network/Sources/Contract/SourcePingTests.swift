//
//  SourcePingTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 9/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("SourcePing")
struct SourcePingTests {
    @Test(arguments: [
            (CancellationError() as Error, PingStatus.Reason.timedOut),
            (NetworkError.timeout, .timedOut),
            (NetworkError.offline, .offline),
            (NetworkError.failed(URLError(.cannotFindHost)), .unreachable),
        ])
    func reasons(error: Error, expected: PingStatus.Reason) {
        let reason = PingStatus.Reason(error)

        #expect(reason == expected)
    }

    @Test
    func badResponse() throws {
        let response = try #require(HTTPURLResponse(
            url: URL(string: "https://source.test")!, statusCode: 503, httpVersion: nil, headerFields: nil))

        let reason = PingStatus.Reason(NetworkError.badResponse(status: 503, response: response))

        #expect(reason == .status(503))
    }

    @Test(arguments: [
            (["cf-mitigated": "challenge"], PingStatus.Reason.challenged),
            (["CF-Mitigated": "Challenge"], .challenged),
            ([:], .status(403)),
        ])
    func challengedPing(headers: [String: String], expected: PingStatus.Reason) async {
        let source = FakeSource()
        let network = StubNetwork([
            Seed.url: .init(status: 403, headers: headers)
        ])

        let result = await source.ping(using: network)

        #expect(result.status == .down(expected))
    }
}
