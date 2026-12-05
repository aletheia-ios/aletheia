//
//  FailureTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("Failure")
struct FailureTests {

    private struct Plain: Error {}

    private struct Localized: LocalizedError {
        var errorDescription: String? { "Localized Title" }
        var recoverySuggestion: String? { "Try the other thing." }
    }

    private struct Permanent: DescribableError {
        var errorDescription: String? { "Permanent" }
        var failureReason: String? { "It will not work." }
        var isRetryable: Bool { false }
    }

    @Test(arguments: [
        CancellationError() as any Error, NetworkError.cancelled,
        NetworkError.failed(URLError(.cancelled)),
        TrackerError.cancelled, CaptureFailure.cancelled, URLError(.cancelled),
    ])
    func cancellations(error: any Error) {
        #expect(Failure.isCancellation(error))
    }

    @Test(arguments: [
        NetworkError.offline as any Error, URLError(.timedOut), TrackerError.offline, Plain(),
    ])
    func notCancellations(error: any Error) {
        #expect(!Failure.isCancellation(error))
    }

    @Test
    func presentingDropsCancellation() {
        #expect(Failure(presenting: CancellationError()) == nil)
    }

    @Test
    func describable() {
        let failure = Failure(Permanent())

        #expect(
            failure == Failure(title: "Permanent", message: "It will not work.", isRetryable: false)
        )
        #expect(failure.sentence == "It will not work.")
    }

    @Test
    func localized() {
        let failure = Failure(Localized())

        #expect(
            failure
                == Failure(
                    title: "Localized Title", message: "Try the other thing.", isRetryable: true))
    }

    @Test
    func opaque() {
        let failure = Failure(Plain(), fallback: "Couldn't Save")

        #expect(failure.title == "Couldn't Save")
        #expect(failure.message == "Something unexpected went wrong. Try again.")
        #expect(failure.isRetryable)
    }

    @Test
    func sentenceFallsBackToTitle() {
        let failure = Failure(title: "Title", message: "", isRetryable: true)

        #expect(failure.sentence == "Title")
    }

    @Test
    func networkDecodingIsPermanent() {
        let decoding = DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: ""))

        let failure = Failure(NetworkError.decoding(type: "Model", error: decoding))

        #expect(failure.title == "Unexpected Response")
        #expect(!failure.isRetryable)
    }

    @Test
    func offline() {
        let offline = Failure(NetworkError.offline)
        let timeout = Failure(NetworkError.timeout)

        #expect(offline.isOffline)
        #expect(!timeout.isOffline)
    }

    @Test
    func forbidden() throws {
        let url = try #require(URL(string: "https://example.com"))
        func response(_ status: Int) throws -> NetworkError {
            let http = try #require(
                HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
            return .badResponse(status: status, response: http)
        }

        let forbidden = Failure(try response(403))
        let unavailable = Failure(try response(503))

        #expect(forbidden.title == "Access Denied")
        #expect(unavailable.title == "Server Returned an Error")
    }

    @Test
    func unreadable() {
        let failure = Failure(
            ScriptCodec.error(code: "parse", message: "bad url", status: nil, url: nil))

        #expect(failure.title == "Couldn't Read the Page")
        #expect(failure.isRetryable)
    }
}
