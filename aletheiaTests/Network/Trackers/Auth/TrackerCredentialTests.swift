//
//  TrackerCredentialTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("TrackerCredential")
struct TrackerCredentialTests {

    private func credential(expires: Date?, refresh: String? = nil) -> TrackerCredential {
        TrackerCredential(
            accessToken: "access", refreshToken: refresh, expiresDate: expires, username: "reader",
            scoreFormat: .point10)
    }

    private func jwt(_ payload: String) -> String {
        let encoded = Data(payload.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "header.\(encoded).signature"
    }

    private let now = Date(timeIntervalSince1970: 1_767_571_200)

    @Test
    func noExpiry() {
        #expect(credential(expires: nil).isValid(now: now))
    }

    @Test
    func futureExpiry() {
        #expect(credential(expires: now.addingTimeInterval(3600)).isValid(now: now))
    }

    @Test
    func skewedExpiry() {
        let subject = credential(expires: now.addingTimeInterval(120))

        #expect(subject.isValid(now: now) == false)
        #expect(subject.isValid(skew: 0, now: now))
    }

    @Test
    func expiredWithoutRefresh() {
        #expect(credential(expires: .distantPast).needsReauthentication)
    }

    @Test
    func expiredWithRefresh() {
        let subject = credential(expires: .distantPast, refresh: "r")

        #expect(subject.isRefreshable)
        #expect(subject.needsReauthentication == false)
    }

    @Test
    func apply() throws {
        var request = URLRequest(url: try #require(URL(string: "https://example.test")))

        credential(expires: nil).apply(to: &request)

        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access")
    }

    @Test
    func jwtExpiry() {
        let expiry = TrackerCredential.expiry(inJWT: jwt(#"{"sub":"1","exp":1893456000}"#))

        #expect(expiry == Date(timeIntervalSince1970: 1_893_456_000))
    }

    @Test
    func jwtUrlSafe() {
        let token = jwt(#"{"n":"??>>","exp":2000000000}"#)

        let expiry = TrackerCredential.expiry(inJWT: token)

        #expect(token.contains("_") || token.contains("-"))
        #expect(expiry == Date(timeIntervalSince1970: 2_000_000_000))
    }

    @Test(arguments: ["opaque", "a.b", "a.!!!.c", "header.e30.signature"])
    func jwtUnusable(token: String) {
        #expect(TrackerCredential.expiry(inJWT: token) == nil)
    }

    @Test
    func decodesOlderShape() throws {
        let data = Data(
            #"{"accessToken":"a","username":"u","scoreFormat":"POINT_5","issuedDate":0,"legacy":1}"#
                .utf8)

        let decoded = try JSONDecoder().decode(TrackerCredential.self, from: data)

        #expect(decoded.accessToken == "a")
        #expect(decoded.refreshToken == nil)
        #expect(decoded.expiresDate == nil)
        #expect(decoded.scoreFormat == .point5)
    }

    @Test
    func roundTrip() throws {
        var subject = credential(expires: Date(timeIntervalSince1970: 100), refresh: "r")
        subject.avatar = URL(string: "https://cdn.test/a.png")

        let decoded = try JSONDecoder().decode(
            TrackerCredential.self, from: try JSONEncoder().encode(subject))

        #expect(decoded == subject)
    }
}
