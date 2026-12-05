//
//  SourceRecord+ReconcileTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("SourceRecord+Reconcile")
struct SourceRecordReconcileTests {

    private func package(_ slug: String, name: String = "Renamed", hash: String = "new")
        -> SourceRecord
    {
        SourceRecord(
            slug: slug, name: name, hash: hash, baseURL: Seed.url, referer: Seed.url,
            version: "2.0.0")
    }

    private func row(_ slug: String, in client: DatabaseClient) throws -> SourceRecord? {
        try client.reader.read { db in
            try SourceRecord.filter(SourceRecord.Columns.slug == slug).fetchOne(db)
        }
    }

    @Test
    func missingIsMarked() async throws {
        let client = try DatabaseClient(inMemory: ())
        _ = try await client.writer.write { db in try Seed.source("moe.test.gone", in: db) }

        try await client.writer.write { db in
            try SourceRecord.reconcile(
                with: [], scope: { $0.ecosystem == SourceEcosystemID.aletheia }, in: db)
        }

        let row = try #require(try row("moe.test.gone", in: client))
        #expect(row.installed == false)
    }

    @Test
    func missingKeepsOrigins() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (source, origin) = try await client.writer.write { db in
            let source = try Seed.source("moe.test.gone", in: db)
            let series = try Seed.series(in: db)
            return (source, try Seed.origin(series: series, source: source, in: db))
        }

        try await client.writer.write { db in
            try SourceRecord.reconcile(
                with: [], scope: { $0.ecosystem == SourceEcosystemID.aletheia }, in: db)
        }

        let stored = try await client.reader.read { db in
            try OriginRecord.fetchOne(db, key: origin.id!.rawValue)
        }
        #expect(stored?.sourceId == source.id)
    }

    @Test
    func updateKeepsChoices() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            var source = SourceRecord(
                slug: "moe.test.kept", name: "Old", hash: "old", baseURL: Seed.url,
                referer: Seed.url, pinned: true, disabled: true, installed: false,
                hideFromSearch: .hidden, requiresFaceId: true)
            try source.insert(db)
        }

        try await client.writer.write { db in
            try SourceRecord.reconcile(
                with: [package("moe.test.kept")],
                scope: { $0.ecosystem == SourceEcosystemID.aletheia }, in: db)
        }

        let row = try #require(try row("moe.test.kept", in: client))
        #expect(row.pinned)
        #expect(row.disabled)
        #expect(row.hideFromSearch == .hidden)
        #expect(row.requiresFaceId)
        #expect(row.installed)
        #expect(row.name == "Renamed")
        #expect(row.hash == "new")
        #expect(row.version == "2.0.0")
    }

    @Test
    func newIsInserted() async throws {
        let client = try DatabaseClient(inMemory: ())

        try await client.writer.write { db in
            try SourceRecord.reconcile(
                with: [package("moe.test.new", name: "New")],
                scope: { $0.ecosystem == SourceEcosystemID.aletheia }, in: db)
        }

        let row = try #require(try row("moe.test.new", in: client))
        #expect(row.name == "New")
        #expect(row.installed)
        #expect(row.pinned == false)
    }

    @Test
    func scopeSkipsOtherEcosystem() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            try Seed.source("moe.test.native", in: db)
            var mihon = SourceRecord(
                mihon: 42, name: "Mihon", baseURL: Seed.url, referer: Seed.url)
            try mihon.insert(db)
        }

        try await client.writer.write { db in
            try SourceRecord.reconcile(
                with: [], scope: { $0.ecosystem == SourceEcosystemID.aletheia }, in: db)
        }

        let native = try #require(try row("moe.test.native", in: client))
        let mihon = try #require(try row("mihon-42", in: client))
        #expect(native.installed == false)
        #expect(mihon.installed)
        #expect(mihon.externalId == 42)
    }

    @Test
    func scopeIgnoresSlugPrefix() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            try Seed.source("mihon-lookalike", in: db)
            var mihon = SourceRecord(
                mihon: 42, name: "Mihon", baseURL: Seed.url, referer: Seed.url)
            try mihon.insert(db)
        }

        try await client.writer.write { db in
            try SourceRecord.reconcile(
                with: [], scope: { $0.ecosystem == SourceEcosystemID.mihon }, in: db)
        }

        let lookalike = try #require(try row("mihon-lookalike", in: client))
        let mihon = try #require(try row("mihon-42", in: client))
        #expect(lookalike.installed)
        #expect(mihon.installed == false)
    }

    @Test
    func scopeUpdatesMihonMetadata() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            var row = SourceRecord(
                mihon: 42, name: "Old", baseURL: Seed.url, referer: Seed.url,
                packageName: "old", lang: "en", extensionVersionCode: 1)
            try row.insert(db)
        }

        try await client.writer.write { db in
            let incoming = SourceRecord(
                mihon: 42, name: "New", baseURL: Seed.url, referer: Seed.url,
                packageName: "new", lang: "zh-Hant", extensionVersionCode: 9)
            try SourceRecord.reconcile(
                with: [incoming], scope: { $0.ecosystem == SourceEcosystemID.mihon }, in: db)
        }

        let row = try #require(try row("mihon-42", in: client))
        #expect(row.name == "New")
        #expect(row.packageName == "new")
        #expect(row.lang == "zh-Hant")
        #expect(row.extensionVersionCode == 9)
        #expect(row.ecosystem == SourceEcosystemID.mihon)
        #expect(row.externalId == 42)
        #expect(row.installed)
    }

    @Test
    func updateKeepsIdentity() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            var row = SourceRecord(
                mihon: 42, name: "Old", baseURL: Seed.url, referer: Seed.url)
            try row.insert(db)
        }

        try await client.writer.write { db in
            var incoming = SourceRecord(
                mihon: 43, name: "Other", baseURL: Seed.url, referer: Seed.url)
            incoming.slug = "mihon-42"
            try SourceRecord.reconcile(
                with: [incoming], scope: { $0.ecosystem == SourceEcosystemID.mihon }, in: db)
        }

        let row = try #require(try row("mihon-42", in: client))
        #expect(row.name == "Other")
        #expect(row.ecosystem == SourceEcosystemID.mihon)
        #expect(row.externalId == 42)
    }
}
