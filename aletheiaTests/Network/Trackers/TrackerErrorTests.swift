//
//  TrackerErrorTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("TrackerError")
struct TrackerErrorTests {

    @Test(arguments: [TrackerError.notConfigured, .signedOut, .reauthenticationRequired])
    func terminal(error: TrackerError) {
        #expect(error.isTerminal)
        #expect(error.isRetryable == false)
    }

    @Test(arguments: [
            TrackerError.throttled(retryAfter: 5), .rejected("no"), .unavailable, .offline,
        ])
    func retryable(error: TrackerError) {
        #expect(error.isTerminal == false)
        #expect(error.isRetryable)
    }

    @Test
    func cancelled() {
        #expect(TrackerError.cancelled.isRetryable == false)
        #expect(TrackerError.cancelled.isTerminal == false)
    }

    @Test
    func rejectedDescription() {
        let error = TrackerError.rejected("Token lacks library.write")

        #expect(error.errorDescription == "Token lacks library.write")
        #expect(error.failureReason == "The service refused the change.")
    }
}
