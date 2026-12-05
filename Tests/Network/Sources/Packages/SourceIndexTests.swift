//
//  SourceIndexTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("SourceIndex")
struct SourceIndexTests {

    private let indexURL = URL(string: "https://lists.example.test/aletheia/index.json")!

    private func entry(
        slug: String = "moe.test.alpha",
        minAppVersion: String = "1.0",
        contractVersion: String = "1.0",
        contentRating: String = "mixed",
        downloadURL: String = "packages/alpha.zip",
        iconURL: String = "https://cdn.example.test/alpha.png"
    ) -> [String: Any] {
        [
            "slug": slug, "name": "Alpha", "version": "1.0.0", "minAppVersion": minAppVersion,
            "contractVersion": contractVersion, "contentRating": contentRating,
            "languages": ["en"], "size": 1024, "sha256": "abc",
            "updatedDate": "2026-09-01T00:00:00Z", "downloadURL": downloadURL, "iconURL": iconURL,
        ]
    }

    private func decode(_ entries: [[String: Any]]) throws -> SourceIndex {
        let object: [String: Any] = [
            "name": "Test List", "updatedDate": "2026-09-01T00:00:00.000Z", "sources": entries,
        ]
        return try SourceIndex.decode(
            try JSONSerialization.data(withJSONObject: object), from: indexURL)
    }

    @Test
    func decodes() throws {
        let index = try decode([entry(), entry(slug: "moe.test.beta")])

        #expect(index.name == "Test List")
        #expect(index.sources.map(\.slug) == ["moe.test.alpha", "moe.test.beta"])
        #expect(index.sources.first?.replaces == [])
        #expect(index.sources.first?.builtWith == nil)
    }

    @Test
    func resolvesURLs() throws {
        let index = try decode([entry()])

        let decoded = try #require(index.sources.first)
        #expect(
            decoded.downloadURL.absoluteString
                == "https://lists.example.test/aletheia/packages/alpha.zip")
        #expect(decoded.iconURL.absoluteString == "https://cdn.example.test/alpha.png")
    }

    @Test(arguments: [
        ["contentRating": "unknown"], ["slug": "../evil"], ["downloadURL": "ftp://x.test/a.zip"],
        ["contractVersion": "one"],
    ])
    func skipsBadEntry(override: [String: String]) throws {
        let bad = entry(slug: "moe.test.bad").merging(override) { _, new in new }

        let index = try decode([entry(), bad, entry(slug: "moe.test.beta")])

        #expect(index.sources.map(\.slug) == ["moe.test.alpha", "moe.test.beta"])
    }

    @Test
    func requiresIndexURL() throws {
        let data = try JSONSerialization.data(withJSONObject: entry())

        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(SourceIndex.Entry.self, from: data)
        }
    }

    @Test
    func appTooOld() throws {
        let index = try decode([entry(minAppVersion: "999.0")])

        let blocked = index.sources.first?.blocked

        #expect(blocked == .appTooOld("999.0"))
    }

    @Test
    func contractUnsupported() throws {
        let index = try decode([entry(minAppVersion: "999.0", contractVersion: "99.0")])

        let blocked = index.sources.first?.blocked

        #expect(blocked == .contractUnsupported(ContractVersion(major: 99, minor: 0)))
    }

    @Test
    func notBlocked() throws {
        let index = try decode([entry(minAppVersion: "0.0.1")])

        let blocked = index.sources.first?.blocked

        #expect(blocked == nil)
    }

    @Test
    func adult() throws {
        let index = try decode([entry(contentRating: "adult")])

        let adult = index.sources.first?.adult

        #expect(adult == true)
    }
}
