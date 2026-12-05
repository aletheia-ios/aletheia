//
//  OriginMigrationCommitterTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@MainActor
@Suite("OriginMigrationCommitter")
struct OriginMigrationCommitterTests {

    private struct Seeded {
        let series: SeriesRecord
        let old: OriginRecord
        let target: SourceRecord
    }

    private nonisolated static let slug = "tower"

    private static var candidate: MigrationCandidate {
        MigrationCandidate(
            sourceSlug: "beta", stub: SeriesStub(slug: slug, title: "Tower", cover: nil))
    }

    private static func target() -> FakeSource {
        var source = FakeSource(slug: "beta")
        source.detail = SeriesDetail(
            slug: slug, title: "Tower", altTitles: [], synopsis: "", url: Seed.url,
            classification: .Safe, publication: .Ongoing, covers: [], tags: [], authors: [])
        source.entries = [1, 2, 3].map {
            ChapterEntry(
                slug: "beta-\($0)", title: "", number: $0, language: .english, scanlator: "Group",
                url: Seed.url, publishedDate: .now)
        }
        return source
    }

    private func seeded(in client: DatabaseClient) async throws -> Seeded {
        try await client.writer.write { db in
            let alpha = try Seed.source("alpha", in: db)
            let beta = try Seed.source("beta", in: db)
            let series = try Seed.series(title: "Tower", in: db)
            let old = try Seed.origin("old", series: series, source: alpha, in: db)
            try Seed.chapter(1, origin: old, progress: 1, in: db)
            try Seed.chapter(2, origin: old, progress: 0.5, in: db)
            try Seed.chapter(4, origin: old, progress: 1, in: db)
            return Seeded(series: series, old: old, target: beta)
        }
    }

    private func committer(
        _ client: DatabaseClient,
        sources: [Source]? = nil,
        mode: OriginMigrationMode
    ) -> OriginMigrationCommitter {
        let sources = sources ?? [Self.target()]
        let registry = Compositor.Registry(sources: sources, database: client)
        return OriginMigrationCommitter(
            database: client, registry: registry,
            refresher: Compositor.Refresh(database: client, registry: registry), mode: mode)
    }

    private static func entry(_ seeded: Seeded) -> SourceMigrationEntry {
        SourceMigrationEntry(
            id: seeded.old.id!, seriesId: seeded.series.id!, title: "Tower", cover: nil)
    }

    private func origins(of series: SeriesRecord, in client: DatabaseClient) throws -> [String] {
        try client.reader.read { db in
            try OriginRecord
                .filter(OriginRecord.Columns.seriesId == series.id!.rawValue)
                .order(OriginRecord.Columns.priority)
                .fetchAll(db)
                .map { "\($0.slug):\($0.priority)" }
        }
    }

    private func progress(onSlug slug: String, in client: DatabaseClient) throws -> [Double: Double]
    {
        try client.reader.read { db in
            let origin = try #require(
                try OriginRecord.filter(OriginRecord.Columns.slug == slug).fetchOne(db))
            let chapters =
                try ChapterRecord
                .filter(ChapterRecord.Columns.originId == origin.id!.rawValue)
                .fetchAll(db)
            return Dictionary(uniqueKeysWithValues: chapters.map { ($0.number, $0.progress) })
        }
    }

    @Test
    func migrate() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try await seeded(in: client)
        let committer = committer(client, mode: .migrate)

        let outcome = await committer.commit(Self.entry(seeded), candidate: Self.candidate)

        #expect(outcome == .saved)
        #expect(try origins(of: seeded.series, in: client) == ["tower:0"])
        #expect(try progress(onSlug: Self.slug, in: client) == [1: 1, 2: 0.5, 3: 0])
    }

    @Test
    func copy() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try await seeded(in: client)
        let committer = committer(client, mode: .copy)

        let outcome = await committer.commit(Self.entry(seeded), candidate: Self.candidate)

        #expect(outcome == .saved)
        #expect(try origins(of: seeded.series, in: client) == ["tower:0", "old:1"])
        #expect(try progress(onSlug: "old", in: client) == [1: 1, 2: 0.5, 4: 1])
    }

    @Test
    func reuse() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try await seeded(in: client)
        _ = try await client.writer.write { db in
            try Seed.origin(
                Self.slug, series: seeded.series, source: seeded.target, priority: 1, in: db)
        }
        let committer = committer(client, mode: .copy)

        let outcome = await committer.commit(Self.entry(seeded), candidate: Self.candidate)

        #expect(outcome == .saved)
        #expect(try origins(of: seeded.series, in: client) == ["tower:0", "old:1"])
    }

    @Test
    func missingSource() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try await seeded(in: client)
        let committer = committer(client, sources: [], mode: .migrate)

        let outcome = await committer.commit(Self.entry(seeded), candidate: Self.candidate)

        #expect(outcome == .failed("That source is no longer installed."))
        #expect(try origins(of: seeded.series, in: client) == ["old:0"])
    }

    @Test
    func detailsFailure() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try await seeded(in: client)
        var failing = Self.target()
        failing.failure = NetworkError.offline
        let committer = committer(client, sources: [failing], mode: .migrate)

        let outcome = await committer.commit(Self.entry(seeded), candidate: Self.candidate)

        guard case .failed = outcome else {
            Issue.record("expected a failure, got \(outcome)")
            return
        }
        #expect(try origins(of: seeded.series, in: client) == ["old:0"])
    }
}
