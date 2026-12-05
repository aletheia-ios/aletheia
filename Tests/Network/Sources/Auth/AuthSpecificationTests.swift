//
//  AuthSpecificationTests.swift
//  Tests
//
//  Created by Angelo Carasig on 20/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("AuthSpecification")
struct AuthSpecificationTests {

    private func manifest(_ json: String) throws -> AuthManifest {
        try JSONDecoder().decode(AuthManifest.self, from: Data(json.utf8))
    }

    private var minimal: String {
        """
        {
            "requirements": [{ "cookie": "cf_clearance" }],
            "challengeURL": "https://example.com",
            "maneuver": "tap the checkbox",
            "interactive": true
        }
        """
    }

    @Test
    func wallDefaults() throws {
        let decoded = try manifest(minimal)

        #expect(decoded.wall == .challenge)
    }

    @Test
    func wallDecodes() throws {
        let json = minimal.replacingOccurrences(
            of: "\"interactive\": true", with: "\"interactive\": true, \"wall\": \"login\"")

        let decoded = try manifest(json)
        let specification = AuthSpecification(manifest: decoded, challengeURL: Seed.url)

        #expect(decoded.wall == .login)
        #expect(specification.wall == .login)
    }

    @Test
    func wallSurvivesTargeting() throws {
        let decoded = try manifest(
            minimal.replacingOccurrences(
                of: "\"interactive\": true", with: "\"interactive\": true, \"wall\": \"login\""))
        let specification = AuthSpecification(
            manifest: decoded, challengeURL: URL(string: "https://example.com")!)

        let retargeted = specification.targeting(URL(string: "https://example.com/api/titles")!)

        #expect(retargeted.wall == .login)
        #expect(retargeted.challengeURL.path() == "/api/titles")
    }

    @Test
    func pinnedIgnoresTargeting() throws {
        let decoded = try manifest(
            minimal.replacingOccurrences(
                of: "\"interactive\": true",
                with: "\"interactive\": true, \"pinChallengeURL\": true"))
        let specification = AuthSpecification(
            manifest: decoded, challengeURL: URL(string: "https://example.com")!)

        let retargeted = specification.targeting(URL(string: "https://example.com/api/titles")!)

        #expect(retargeted.challengeURL.path() == "")
    }

    @Test(arguments: [
        ([AuthRequirement.cookie(name: "cf_clearance", optional: true)], true),
        ([], true),
        ([.cookie(name: "cf_clearance")], false),
        ([.cookie(name: "cf_clearance"), .cookie(name: "session", optional: true)], false),
        (
            [
                .cookie(name: "cf_clearance", optional: true),
                .meta(name: "csrf-token", header: "X-CSRF-TOKEN"),
            ], false
        ),
    ])
    func requiresNothing(requirements: [AuthRequirement], expected: Bool) {
        let specification = AuthSpecification(
            requirements: requirements,
            challengeURL: Seed.url,
            userAgent: nil,
            maneuver: "",
            interactive: true
        )

        let result = specification.requiresNothing

        #expect(result == expected)
    }

    private func specification(_ requirements: [AuthRequirement]) -> AuthSpecification {
        AuthSpecification(
            requirements: requirements,
            challengeURL: Seed.url,
            userAgent: nil,
            maneuver: "",
            interactive: true
        )
    }

    private func cookie(_ name: String, expires: Date? = nil) -> HTTPCookie {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name, .value: "value", .domain: "example.com", .path: "/",
        ]
        if let expires { properties[.expires] = expires }

        return HTTPCookie(properties: properties)!
    }

    @Test
    func quietPageFinishesWhenRequirementsMet() {
        let specification = specification([.cookie(name: "session")])

        let result = specification.extract(
            from: [cookie("session", expires: Date(timeIntervalSinceNow: 86400))], quiet: true)

        #expect(result?.cookies == ["session": "value"])
        #expect(result?.expiries.count == 1)
    }

    @Test
    func quietPageFailsWhenRequirementsMissing() {
        let specification = specification([.cookie(name: "session")])

        let result = specification.extract(from: [cookie("other")], quiet: true)

        #expect(result == nil)
    }

    @Test
    func quietPageNeedingNothingNeedsIssuedCookie() {
        let specification = specification([.cookie(name: "cf_clearance", optional: true)])

        let warm = specification.extract(from: [cookie("cf_clearance")], quiet: true)
        let empty = specification.extract(from: [], quiet: true)

        #expect(warm?.cookies == ["cf_clearance": "value"])
        #expect(empty == nil)
    }

    @Test
    func nonQuietPageKeepsEmptyExtraction() {
        let specification = specification([.cookie(name: "cf_clearance", optional: true)])

        let result = specification.extract(from: [])

        #expect(result == .init(cookies: [:], expiries: []))
    }
}
