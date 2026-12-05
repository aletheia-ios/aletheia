//
//  AppLog+MessageTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import CoreML
import Foundation
import Kingfisher
import Testing

@testable import Aletheia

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
        let message: AppLog.Message =
            "refresh failed - \(NetworkError.badResponse(status: 503, response: HTTPURLResponse()))"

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
        (
            ModelError.sideFile(name: "weight.bin", reason: "sha256 mismatch"),
            "weight.bin sha256 mismatch"
        ),
        (
            .unsupportedContract(found: "aletheia.panel-detector/2"),
            "contract aletheia.panel-detector/2"
        ),
        (
            .malformed("logits shape [1, 300, 4], expected [1, 300, 3]"),
            "logits shape [1, 300, 4], expected [1, 300, 3]"
        ),
        (.compile(MLModelError(.io)), "compile, core ml error \(MLModelError.Code.io.rawValue)"),
        (
            .load(MLModelError(.generic)),
            "load, core ml error \(MLModelError.Code.generic.rawValue)"
        ),
    ])
    func modelDescriptions(error: ModelError, expected: String) {
        #expect(AppLog.describe(error) == expected)
    }

    @Test
    func coreMLUnderlying() {
        let inner = NSError(
            domain: NSPOSIXErrorDomain, code: 12,
            userInfo: [NSLocalizedDescriptionKey: "secret detail"])
        let error = MLModelError(.generic, userInfo: [NSUnderlyingErrorKey: inner])

        let description = AppLog.describe(error)

        #expect(
            description
                == "core ml error \(MLModelError.Code.generic.rawValue) (NSPOSIXErrorDomain 12)")
    }

    @Test
    func imageHTTPError() throws {
        let response = try #require(
            HTTPURLResponse(
                url: URL(string: "https://pages.test/1.jpg")!, statusCode: 404, httpVersion: nil,
                headerFields: nil))
        let error = KingfisherError.responseError(
            reason: .invalidHTTPStatusCode(response: response))

        #expect(AppLog.describe(error) == "http 404")
        #expect(AppLog.level(for: error) == .warning)
    }

    @Test
    func imageTransportError() {
        let error = KingfisherError.responseError(
            reason: .URLSessionError(error: URLError(.timedOut)))

        #expect(AppLog.describe(error) == "url error \(URLError.Code.timedOut.rawValue)")
        #expect(AppLog.level(for: error) == .warning)
    }

    @Test
    func translationDescription() {
        #expect(AppLog.describe(TranslationError.undetectable) == "translation undetectable")
    }

    @Test(arguments: [
        (URLError(.timedOut) as any Error, AppLog.Level.warning),
        (TranslationError.offline, .warning), (TranslationError.undetectable, .error),
        (NetworkError.encoding(Opaque()), .error), (NetworkError.offline, .warning),
        (CocoaError(.fileWriteOutOfSpace), .warning), (CocoaError(.fileWriteUnknown), .error),
        (TrackerError.unavailable, .warning), (Opaque(), .error),
        (
            ModelError.download(
                file: "weight.bin", done: 0, total: 1, underlying: NetworkError.offline), .warning
        ),
        (ModelError.notEnoughSpace(needed: 2, free: 1), .warning),
        (ModelError.unsupportedContract(found: nil), .warning),
        (ModelError.sideFile(name: "weight.bin", reason: "sha256 mismatch"), .error),
        (ModelError.compile(Opaque()), .error),
    ])
    func levels(error: any Error, expected: AppLog.Level) {
        #expect(AppLog.level(for: error) == expected)
    }
}
