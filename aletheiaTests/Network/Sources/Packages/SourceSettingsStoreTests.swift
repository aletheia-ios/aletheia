//
//  SourceSettingsStoreTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing
@testable import aletheia

@Suite("SourceSettingsStore")
struct SourceSettingsStoreTests {

    private let slug = "moe.test.source"

    private let declared: [SourceSetting] = [
        .text(id: "lang", name: "Language", placeholder: nil, optional: false),
        .secret(id: "token", name: "Token", optional: false),
        .toggle(id: "nsfw", name: "Adult", default: false),
        .select(id: "mode", name: "Mode", options: [], default: "fast"),
        .text(id: "note", name: "Note", placeholder: nil, optional: true),
    ]

    private struct Harness {
        let client: DatabaseClient
        let secrets: KeychainStore
        let store: SourceSettingsStore

        init(slug: String) async throws {
            client = try DatabaseClient(inMemory: ())
            secrets = KeychainStore(service: "moe.aletheia.tests.\(UUID())")
            store = SourceSettingsStore(
                database: client, registry: Seed.registry(client), secrets: secrets)
            try await client.writer.write { db in _ = try Seed.source(slug, in: db) }
        }

        func rows(_ slug: String) throws -> [String: String] {
            try client.reader.read { db in
                let rows =
                    try SourceSettingRecord
                    .filter(SourceSettingRecord.Columns.sourceSlug == slug)
                    .fetchAll(db)
                return Dictionary(uniqueKeysWithValues: rows.map { ($0.settingId, $0.value) })
            }
        }
    }

    @Test
    func save() async throws {
        let harness = try await Harness(slug: slug)
        defer { harness.secrets.deleteAll() }
        try await harness.client.writer.write { db in
            var stale = SourceSettingRecord(sourceSlug: slug, settingId: "note", value: "old")
            try stale.insert(db)
        }

        try await harness.store.save(
            ["lang": " en ", "token": "abc", "nsfw": "true", "note": "   ", "unknown": "x"],
            for: slug, declared: declared)

        #expect(try harness.rows(slug) == ["lang": "en", "nsfw": "true"])
        #expect(
            try harness.secrets.load(SourceSettingValues.self, account: slug) == ["token": "abc"])
    }

    @Test
    func saveClearsSecret() async throws {
        let harness = try await Harness(slug: slug)
        defer { harness.secrets.deleteAll() }
        try harness.secrets.save(["token": "abc"], account: slug)

        try await harness.store.save(["lang": "en", "token": " "], for: slug, declared: declared)

        #expect(try harness.secrets.load(SourceSettingValues.self, account: slug) == nil)
        #expect(try harness.rows(slug) == ["lang": "en"])
    }

    @Test
    func values() async throws {
        let harness = try await Harness(slug: slug)
        defer { harness.secrets.deleteAll() }
        try await harness.client.writer.write { db in
            for (id, value) in [("nsfw", "true"), ("token", "row")] {
                var row = SourceSettingRecord(sourceSlug: slug, settingId: id, value: value)
                try row.insert(db)
            }
        }
        try harness.secrets.save(["token": "secret"], account: slug)

        let values = harness.store.values(for: slug, declared: declared)

        #expect(values == ["nsfw": "true", "mode": "fast", "token": "secret"])
    }

    @Test
    func missing() {
        let missing = SourceSettingsStore.missing(
            declared, in: ["lang": "", "nsfw": "", "note": "", "mode": ""])

        #expect(missing.map(\.id) == ["lang", "token"])
    }
}
