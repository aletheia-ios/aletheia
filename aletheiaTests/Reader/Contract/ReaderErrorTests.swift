//
//  ReaderErrorTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("ReaderError")
struct ReaderErrorTests {

    @Test(arguments: [
            (ReaderError.notFound(4), false),
            (.noPages(4), false),
            (.unavailable(4), false),
            (.fetchFailed(4, reason: "boom"), true),
            (.offline(4), true),
        ])
    func retryable(error: ReaderError, retryable: Bool) {
        #expect(error.chapter == 4)
        #expect(error.isRetryable == retryable)
    }

    @Test
    func fetchReason() {
        let reason = ReaderError.fetchFailed(1, reason: "Server said no.").failureReason

        #expect(reason == "Server said no.")
    }
}
