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

    private let start = ContinuousClock.now

    @Test
    func countsACapture() {
        let before = AuthInterlude.elapsed(at: start)

        AuthInterlude.began(at: start)
        AuthInterlude.ended(at: start + .seconds(5))

        #expect(AuthInterlude.elapsed(at: start + .seconds(5)) - before == .seconds(5))
    }

    @Test
    func countsWhileRunning() {
        let before = AuthInterlude.elapsed(at: start)

        AuthInterlude.began(at: start)
        let during = AuthInterlude.elapsed(at: start + .seconds(5))
        AuthInterlude.ended(at: start + .seconds(5))

        #expect(during - before == .seconds(5))
    }

    @Test
    func ignoresIdleTime() {
        let before = AuthInterlude.elapsed(at: start)

        let after = AuthInterlude.elapsed(at: start + .seconds(5))

        #expect(after == before)
    }

    @Test
    func toleratesUnbalancedEnd() {
        let before = AuthInterlude.elapsed(at: start)

        AuthInterlude.ended(at: start + .seconds(5))

        #expect(AuthInterlude.elapsed(at: start + .seconds(5)) == before)
    }

    @Test
    func toleratesDoubleBegin() {
        let before = AuthInterlude.elapsed(at: start)
        AuthInterlude.began(at: start)

        AuthInterlude.began(at: start + .seconds(5))
        let during = AuthInterlude.elapsed(at: start + .seconds(5)) - before
        AuthInterlude.ended(at: start + .seconds(5))

        #expect(during == .seconds(5))
    }
}
