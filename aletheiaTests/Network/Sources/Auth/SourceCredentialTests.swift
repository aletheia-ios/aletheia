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
        #expect(credential().isValid())
    }

    @Test
    func oldCaptureStaysValid() {
        let captured = Date.now.addingTimeInterval(-86_400)
        let subject = credential(expiresAt: .now.addingTimeInterval(86_400), capturedDate: captured)

        #expect(subject.isValid())
    }

    @Test
    func expiringWithinSkew() {
        let subject = credential(expiresAt: .now.addingTimeInterval(30))

        #expect(!subject.isValid(skew: 60))
    }

    @Test
    func expiringBeyondSkew() {
        let subject = credential(expiresAt: .now.addingTimeInterval(300))

        #expect(subject.isValid(skew: 60))
    }

    @Test
    func legacyCredential() {
        let valid = credential(capturedDate: nil)
        let expired = credential(expiresAt: .now.addingTimeInterval(-1), capturedDate: nil)

        let results = (valid: valid.isValid(), expired: expired.isValid())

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
