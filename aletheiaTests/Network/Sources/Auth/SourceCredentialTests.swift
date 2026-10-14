//
//  SourceCredentialTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("SourceCredential")
struct SourceCredentialTests {

    private let now = Date(timeIntervalSince1970: 1_767_571_200)

    private func credential(
        cookies: [String: String] = [:],
        headers: [String: String]? = nil,
        expiresAt: Date? = nil,
        capturedDate: Date? = .now
    ) -> SourceCredential {
        SourceCredential(
            cookies: cookies, headers: headers, userAgent: "Agent/1.0", expiresAt: expiresAt,
            capturedDate: capturedDate)
    }

    @Test
    func freshIsValid() {
        #expect(credential().isValid(now: now))
    }

    @Test
    func oldCaptureStaysValid() {
        let captured = now.addingTimeInterval(-86_400)
        let subject = credential(expiresAt: now.addingTimeInterval(86_400), capturedDate: captured)

        #expect(subject.isValid(now: now))
    }

    @Test
    func expiringWithinSkew() {
        let subject = credential(expiresAt: now.addingTimeInterval(30))

        #expect(!subject.isValid(skew: 60, now: now))
    }

    @Test
    func expiringBeyondSkew() {
        let subject = credential(expiresAt: now.addingTimeInterval(300))

        #expect(subject.isValid(skew: 60, now: now))
    }

    @Test
    func legacyCredential() {
        let valid = credential(capturedDate: nil)
        let expired = credential(expiresAt: now.addingTimeInterval(-1), capturedDate: nil)

        let results = (valid: valid.isValid(now: now), expired: expired.isValid(now: now))

        #expect(results.valid)
        #expect(!results.expired)
    }

    @Test
    func appliesHeaders() throws {
        var request = URLRequest(url: Seed.url)
        request.setValue("Other/2.0", forHTTPHeaderField: "User-Agent")
        let subject = credential(headers: ["X-CSRF": "token"])

        subject.apply(to: &request)

        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Agent/1.0")
        #expect(request.value(forHTTPHeaderField: "X-CSRF") == "token")
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
    }

    @Test
    func mergesCookies() throws {
        var request = URLRequest(url: Seed.url)
        request.setValue("mature=1", forHTTPHeaderField: "Cookie")
        let subject = credential(cookies: ["cf_clearance": "abc"])

        subject.apply(to: &request)

        #expect(request.value(forHTTPHeaderField: "Cookie") == "mature=1; cf_clearance=abc")
    }

    @Test
    func setsCookies() throws {
        var request = URLRequest(url: Seed.url)
        let subject = credential(cookies: ["cf_clearance": "abc"])

        subject.apply(to: &request)

        #expect(request.value(forHTTPHeaderField: "Cookie") == "cf_clearance=abc")
    }
}
