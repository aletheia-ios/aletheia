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
}
