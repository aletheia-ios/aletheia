//
//  ReaderPageErrorTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Kingfisher
import Testing
@testable import aletheia

@Suite("ReaderPageError")
struct ReaderPageErrorTests {

    @Test(arguments: [
            (ReaderPageError.offline, true),
            (.timedOut, true),
            (.failed, true),
            (.corrupt, false),
            (.tooLarge, true),
            (.unavailable(status: 404), false),
            (.unavailable(status: 503), true),
        ])
    func retryable(error: ReaderPageError, retryable: Bool) {
        #expect(error.isRetryable == retryable)
    }

    @Test(arguments: [
            (URLError.Code.notConnectedToInternet, ReaderPageError.offline),
            (.networkConnectionLost, .offline),
            (.dataNotAllowed, .offline),
            (.timedOut, .timedOut),
            (.badURL, .failed),
        ])
    func transport(code: URLError.Code, expected: ReaderPageError) {
        let error = ReaderPageError(.responseError(reason: .URLSessionError(error: URLError(code))))

        #expect(error == expected)
    }

    @Test
    func otherTransport() {
        let error = ReaderPageError(.responseError(reason: .URLSessionError(error: CancellationError())))

        #expect(error == .failed)
    }
}
