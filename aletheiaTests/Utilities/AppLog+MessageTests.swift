//
//  AppLog+MessageTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("AppLog.Message")
struct AppLogMessageTests {

    private struct Opaque: Error {}

    @Test
    func literalIsCleaned() {
        let message: AppLog.Message = "line\nbreak\ttab"

        #expect(message.value == "line break tab")
        #expect(message.failureLevel == nil)
        #expect(!message.cancelled)
    }

    @Test
    func capped() {
        let long = String(repeating: "a", count: 5_000)

        let message: AppLog.Message = "\(long)"

        #expect(message.value.count == 2_048)
    }

    @Test
    func urlsAreRedacted() {
        let remote = URL(string: "https://example.test/secret/path?token=1")!
        let file = URL(filePath: "/private/var/user/file.txt")

        let message: AppLog.Message = "fetched \(remote) into \(file)"

        #expect(message.value == "fetched example.test into [file]")
    }

    @Test
    func errorCarriesLevel() {
        let message: AppLog.Message = "refresh failed - \(NetworkError.badResponse(status: 503, response: HTTPURLResponse()))"

        #expect(message.value == "refresh failed - http 503")
        #expect(message.failureLevel == .warning)
        #expect(!message.cancelled)
    }

    @Test
    func cancellationFlagged() {
        let message: AppLog.Message = "stopped - \(CancellationError())"

        #expect(message.cancelled)
    }

    @Test(arguments: [
            (NetworkError.cancelled, "network cancelled"), (.offline, "network offline"),
            (.timeout, "network timed out"), (.failed(URLError(.badURL)), "url error -1000"),
        ])
    func networkDescriptions(error: NetworkError, expected: String) {
        #expect(AppLog.describe(error) == expected)
    }

    @Test
    func opaqueDescription() {
        let description = AppLog.describe(Opaque())

        #expect(description.hasSuffix("Opaque code 1"))
    }

    @Test(arguments: [
            (URLError(.timedOut) as any Error, AppLog.Level.warning),
            (TranslationError.offline, .warning), (TranslationError.undetectable, .error),
            (NetworkError.encoding(Opaque()), .error), (NetworkError.offline, .warning),
            (CocoaError(.fileWriteOutOfSpace), .warning), (CocoaError(.fileWriteUnknown), .error),
            (TrackerError.unavailable, .warning), (Opaque(), .error),
        ])
    func levels(error: any Error, expected: AppLog.Level) {
        #expect(AppLog.level(for: error) == expected)
    }
}
