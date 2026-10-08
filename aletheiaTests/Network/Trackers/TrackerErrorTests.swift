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

        let failure = Failure(error, fallback: "Couldn't Sync")

        #expect(failure.title == "Couldn't Sync")
        #expect(failure.message == "Token lacks library.write")
        #expect(error.statusLine == "Token lacks library.write")
    }

    @Test(arguments: [
            (TrackerError.throttled(retryAfter: nil), "Too Many Requests", "Too many requests"),
            (.notFound, "Entry Not Found", "Entry not found"),
            (.unavailable, "Tracker Not Responding", "The tracker isn't responding"),
            (.offline, "No Internet Connection", "No internet connection"),
        ])
    func statusLine(error: TrackerError, title: String, status: String) {
        #expect(error.errorDescription == title)
        #expect(error.statusLine == status)
    }
}
