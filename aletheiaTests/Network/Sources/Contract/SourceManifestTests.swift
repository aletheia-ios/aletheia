//
//  SourceManifestTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("SourceManifest")
struct SourceManifestTests {

    private func manifest(
        slug: String, hosts: [String] = ["example.com"], replaces: [String] = [],
        referer: String? = "https://example.com", headers: [String: Any]? = nil
    ) throws -> SourceManifest {
        var object: [String: Any] = [
            "slug": slug, "name": "Test", "description": "", "version": "1.0.0",
            "minAppVersion": "1.0", "contractVersion": "1.0", "languages": ["en"],
            "baseURL": "https://example.com",
            "hosts": hosts, "contentRating": "mixed",
            "sort": ["options": [], "default": "latest"], "replaces": replaces,
        ]
        object["referer"] = referer
        object["headers"] = headers
        let data = try JSONSerialization.data(withJSONObject: object)
        return try JSONDecoder().decode(SourceManifest.self, from: data)
    }

    @Test(arguments: ["moe.aletheia.mangadex", "com.a-b.c-d", "a.b", "moe.aletheia.site2"])
    func validSlug(slug: String) throws {
        let validated = try SourceManifest.validated(slug)

        #expect(validated == slug)
    }

    @Test(arguments: [
            "mangadex", "Moe.aletheia.x", "../x", "moe/aletheia", "moe..x", "moe.x-", "-moe.x",
            "moe.x.", "moe. x", "", String(repeating: "a.", count: 64) + "ab",
        ])
    func invalidSlug(slug: String) {
        #expect(throws: PackageError.self) { try SourceManifest.validated(slug) }
    }

    @Test
    func decodingRejectsSlug() {
        #expect(throws: PackageError.self) { try manifest(slug: "../evil") }
    }

    @Test(arguments: [["example.com"], ["cdn.example.co.uk", "${host}"], []])
    func validHosts(hosts: [String]) throws {
        let validated = try SourceManifest.validated(hosts: hosts)

        #expect(validated == hosts)
    }

    @Test(arguments: [["com"], ["example.com", "localhost"], [""]])
    func invalidHosts(hosts: [String]) {
        #expect(throws: PackageError.self) { try SourceManifest.validated(hosts: hosts) }
    }

    @Test(arguments: [
            ("moe.aletheia.new", "moe.aletheia.old", SourceManifest.Takeover.sameNamespace("moe.aletheia.old")),
            ("com.evil.x", "moe.aletheia.y", .refused("moe.aletheia.y")),
            ("moe.aletheia.new", "moe.other.old", .refused("moe.other.old")),
            ("moe.aletheia.new", "mangadex", .needsConfirmation("mangadex")),
            ("moe.aletheia.new", "../x", .refused("../x")),
            ("moe.aletheia.new", "moe.aletheia/../x", .refused("moe.aletheia/../x")),
            ("moe.aletheia.new", "", .refused("")),
            ("moe.aletheia.new", "Mangadex", .refused("Mangadex")),
        ])
    func takeover(owner: String, target: String, expected: SourceManifest.Takeover) throws {
        let manifest = try manifest(slug: owner)

        let takeover = manifest.takeover(of: target)

        #expect(takeover == expected)
    }

    @Test
    func takeoversSkipSelf() throws {
        let manifest = try manifest(
            slug: "moe.aletheia.new", replaces: ["moe.aletheia.new", "moe.aletheia.old", "legacy"])

        let takeovers = manifest.takeovers

        #expect(takeovers == [.sameNamespace("moe.aletheia.old"), .needsConfirmation("legacy")])
    }

    @Test
    func missingHeaders() throws {
        let manifest = try manifest(slug: "moe.aletheia.x", referer: nil)

        #expect(manifest.headers == SourceHeaderScopes())
        #expect(manifest.referer == nil)
    }

    @Test
    func legacyReferer() throws {
        let manifest = try manifest(slug: "moe.aletheia.x")

        #expect(manifest.referer == "https://example.com")
    }

    @Test
    func scopedHeaders() throws {
        let declared: [String: Any] = [
            "all": ["User-Agent": "Aletheia/1.0"],
            "api": ["X-Api": "1"],
            "pages": ["Referer": "https://example.com", "Origin": "https://example.com"],
            "covers": ["Referer": "https://cdn.example.com"],
            "ping": ["X-Ping": "1"],
        ]

        let headers = try manifest(slug: "moe.aletheia.x", headers: declared).headers

        #expect(headers.all == ["User-Agent": "Aletheia/1.0"])
        #expect(headers.api == ["X-Api": "1"])
        #expect(headers.pages["Origin"] == "https://example.com")
        #expect(headers.covers == ["Referer": "https://cdn.example.com"])
        #expect(headers.ping == ["X-Ping": "1"])
    }

    @Test
    func noRefusedHeaders() throws {
        let declared: [String: Any] = [
            "all": [
                "User-Agent": "Aletheia/1.0", "HOST": "evil.test", "content-length": "1",
                "Cookie": "a=b", "Referer": "https://example.com", "Origin": "https://example.com",
            ]
        ]

        let headers = try manifest(slug: "moe.aletheia.x", headers: declared).headers

        #expect(
            headers.all == [
                "User-Agent": "Aletheia/1.0", "HOST": "evil.test", "content-length": "1",
                "Cookie": "a=b", "Referer": "https://example.com", "Origin": "https://example.com",
            ])
    }
}
