//
//  TakeoverChoiceTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("TakeoverChoice")
struct TakeoverChoiceTests {

    private func staged(replaces: [String], adopting: [String: [Int64]]) throws
        -> SourceInstaller.Staged
    {
        let object: [String: Any] = [
            "slug": "moe.aletheia.new", "name": "New", "description": "", "version": "1.0.0",
            "minAppVersion": "1.0", "contractVersion": "1.0", "languages": ["en"],
            "baseURL": "https://example.com", "referer": "https://example.com",
            "hosts": ["example.com"], "contentRating": "mixed",
            "sort": ["options": [], "default": "latest"], "replaces": replaces,
        ]
        let manifest = try JSONDecoder().decode(
            SourceManifest.self, from: JSONSerialization.data(withJSONObject: object))

        var staged = SourceInstaller.Staged(
            directory: FileManager.default.temporaryDirectory, manifest: manifest, auth: nil,
            capabilities: [], sha256: "", size: 0, installedVersion: nil)
        staged.adopting = adopting.mapValues { ids in
            ids.map {
                SourceInstaller.Staged.Candidate(seriesId: $0, title: "", cover: nil, path: nil)
            }
        }
        return staged
    }

    @Test
    func refusedAndOffered() throws {
        let staged = try staged(
            replaces: ["moe.aletheia.old", "legacy", "com.other.x", "moe.aletheia.empty"],
            adopting: ["moe.aletheia.old": [1], "legacy": [2], "com.other.x": [3]])

        let refused = TakeoverChoice.refused(in: staged)
        let offered = TakeoverChoice.offered(in: staged).map(\.slug)

        #expect(refused == ["com.other.x"])
        #expect(offered == ["moe.aletheia.old", "legacy"])
    }

    @Test
    func unconfirmedOffersNothing() throws {
        let staged = try staged(replaces: ["legacy"], adopting: ["legacy": [1, 2]])
        let takeover = try #require(TakeoverChoice.offered(in: staged).first)
        let choice = TakeoverChoice()

        let candidates = choice.candidates(for: takeover, in: staged)

        #expect(candidates.isEmpty)
    }

    @Test
    func sameNamespaceOffered() throws {
        let staged = try staged(
            replaces: ["moe.aletheia.old"], adopting: ["moe.aletheia.old": [1, 2]])
        let takeover = try #require(TakeoverChoice.offered(in: staged).first)

        let candidates = TakeoverChoice().candidates(for: takeover, in: staged)

        #expect(candidates.map(\.seriesId) == [1, 2])
    }

    @Test
    func decliningUnticks() throws {
        let staged = try staged(
            replaces: ["legacy", "moe.aletheia.old"],
            adopting: ["legacy": [1, 2], "moe.aletheia.old": [3]])
        let legacy = try #require(TakeoverChoice.offered(in: staged).first { $0.slug == "legacy" })
        var choice = TakeoverChoice()

        choice.toggle(confirming: "legacy", in: staged)
        choice.migrating = [1, 2, 3]

        #expect(choice.picked(for: legacy, in: staged) == 2)

        choice.toggle(confirming: "legacy", in: staged)

        #expect(choice.confirmed.isEmpty)
        #expect(choice.migrating == [3])
    }
}
