//
//  AuthInterludeTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 22/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("AuthInterlude", .serialized)
struct AuthInterludeTests {

    @Test
    func countsACapture() async throws {
        let before = AuthInterlude.elapsed

        AuthInterlude.began()
        try await Task.sleep(for: .milliseconds(50))
        AuthInterlude.ended()

        #expect(AuthInterlude.elapsed - before >= .milliseconds(40))
    }

    @Test
    func countsWhileRunning() async throws {
        let before = AuthInterlude.elapsed

        AuthInterlude.began()
        try await Task.sleep(for: .milliseconds(50))
        let during = AuthInterlude.elapsed
        AuthInterlude.ended()

        #expect(during - before >= .milliseconds(40))
    }

    @Test
    func ignoresIdleTime() async throws {
        let before = AuthInterlude.elapsed

        try await Task.sleep(for: .milliseconds(50))

        #expect(AuthInterlude.elapsed == before)
    }

    @Test
    func toleratesUnbalancedEnd() {
        let before = AuthInterlude.elapsed

        AuthInterlude.ended()

        #expect(AuthInterlude.elapsed == before)
    }

    @Test
    func toleratesDoubleBegin() async throws {
        let before = AuthInterlude.elapsed
        AuthInterlude.began()
        try await Task.sleep(for: .milliseconds(50))

        AuthInterlude.began()
        let during = AuthInterlude.elapsed - before
        AuthInterlude.ended()

        #expect(during >= .milliseconds(40))
    }
}
