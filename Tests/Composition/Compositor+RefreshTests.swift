//
//  Compositor+RefreshTests.swift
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
@Suite("Compositor.Refresh")
struct CompositorRefreshTests {

    private struct Seeded {
        let series: SeriesRecord
        let origin: OriginRecord
    }

    private nonisolated static let published = Date(timeIntervalSince1970: 1_000_000)
    private nonisolated static let read = Date(timeIntervalSince1970: 2_000_000)
    private nonisolated static let added = Date(timeIntervalSince1970: 3_000_000)

    private static func entry(
        _ number: Double, slug: String? = nil, title: String = "",
        published: Date = published
    ) -> ChapterEntry {
        ChapterEntry(
            slug: slug ?? "c\(number)", title: title, number: number, language: .english,
            scanlator: "Group", url: Seed.url, publishedDate: published)
    }

    private static func detail(title: String = "Tower", altTitles: [String] = ["Torre"])
        -> SeriesDetail
    {
        SeriesDetail(
            slug: "tower", title: title, altTitles: altTitles, synopsis: "A tower.", url: Seed.url,
            classification: .Safe, publication: .Ongoing,
            covers: [URL(string: "https://example.test/c.jpg")!],
            tags: ["Action"], authors: ["Ann"])
    }

    private func seeded(in client: DatabaseClient, updatedDate: Date = .distantPast) throws
        -> Seeded
    {
        try client.writer.write { db in
            let series = try Seed.series(
                title: "Tower", configure: { $0.updatedDate = updatedDate }, in: db)
            let origin = try Seed.origin(series: series, source: Seed.source(in: db), in: db)
            return Seeded(series: series, origin: origin)
        }
    }

    private func refresh(_ seeded: Seeded, from source: FakeSource, in client: DatabaseClient) async
        -> OriginRefresher.Outcome
    {
        let refresh = Compositor.Refresh(
            database: client, registry: Compositor.Registry(sources: [source], database: client))
        return await refresh.chapters(
            source: source, seriesSlug: "tower", originId: seeded.origin.id!)
    }

    private func chapters(of origin: OriginRecord, in client: DatabaseClient) throws
        -> [ChapterRecord]
    {
        try client.reader.read { db in
            try ChapterRecord
                .filter(ChapterRecord.Columns.originId == origin.id!.rawValue)
                .order(ChapterRecord.Columns.number)
                .fetchAll(db)
        }
    }

    private func reload(_ origin: OriginRecord, in client: DatabaseClient) throws -> OriginRecord {
        try client.reader.read { db in
            try #require(try OriginRecord.fetchOne(db, key: origin.id!.rawValue))
        }
    }

    private func reload(_ series: SeriesRecord, in client: DatabaseClient) throws -> SeriesRecord {
        try client.reader.read { db in
            try #require(try SeriesRecord.fetchOne(db, key: series.id!.rawValue))
        }
    }

    @Test
    func inserts() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        var source = FakeSource()
        source.entries = [Self.entry(1), Self.entry(2)]

        let outcome = await refresh(seeded, from: source, in: client)

        let stored = try chapters(of: seeded.origin, in: client)
        #expect(outcome == .added(new: 0, found: 2))
        #expect(stored.map(\.number) == [1, 2])
        #expect(stored.allSatisfy { $0.progress == 0 && $0.lastReadDate == nil })
    }

    @Test
    func inheritsReadState() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        try await client.writer.write { db in
            let sibling = try Seed.origin(
                "sibling", series: seeded.series, source: nil, priority: 1, in: db)
            try Seed.chapter(1, origin: sibling, progress: 0.4, in: db)
            var furthest = try Seed.chapter(
                1, origin: sibling, language: .japanese, progress: 1, in: db)
            furthest.lastReadDate = Self.read
            try furthest.update(db)
        }
        var source = FakeSource()
        source.entries = [Self.entry(1), Self.entry(2)]

        _ = await refresh(seeded, from: source, in: client)

        let stored = try chapters(of: seeded.origin, in: client)
        #expect(stored.map(\.progress) == [1, 0])
        #expect(stored.map(\.lastReadDate) == [Self.read, nil])
    }

    @Test
    func keepsReadState() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        let slug = try await client.writer.write { db in
            var chapter = try Seed.chapter(1, origin: seeded.origin, progress: 0.5, in: db)
            chapter.lastReadDate = Self.read
            chapter.addedDate = Self.added
            try chapter.update(db)
            return chapter.slug
        }
        var source = FakeSource()
        source.entries = [Self.entry(1, slug: slug, title: "Renamed")]

        let outcome = await refresh(seeded, from: source, in: client)

        let stored = try #require(try chapters(of: seeded.origin, in: client).first)
        #expect(outcome == .unchanged)
        #expect(stored.title == "Renamed")
        #expect(stored.progress == 0.5)
        #expect(stored.lastReadDate == Self.read)
        #expect(stored.addedDate == Self.added)
    }

    @Test
    func keepsRemovedUpstream() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        try await client.writer.write { db in _ = try Seed.chapter(1, origin: seeded.origin, in: db)
        }
        var source = FakeSource()
        source.entries = [Self.entry(2)]

        let outcome = await refresh(seeded, from: source, in: client)

        #expect(outcome == .added(new: 1, found: 0))
        #expect(try chapters(of: seeded.origin, in: client).map(\.number) == [1, 2])
    }

    @Test
    func copiesAreFound() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        try await client.writer.write { db in _ = try Seed.chapter(1, origin: seeded.origin, in: db)
        }
        var source = FakeSource()
        source.entries = [
            Self.entry(1, slug: "c1-other"), Self.entry(2), Self.entry(2, slug: "c2-other"),
        ]

        let outcome = await refresh(seeded, from: source, in: client)

        #expect(outcome == .added(new: 1, found: 2))
    }

    @Test
    func siblingNumberIsFound() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        try await client.writer.write { db in
            _ = try Seed.chapter(1, origin: seeded.origin, in: db)
            let sibling = try Seed.origin(
                "sibling", series: seeded.series, source: nil, priority: 1, in: db)
            _ = try Seed.chapter(2, origin: sibling, in: db)
        }
        var source = FakeSource()
        source.entries = [Self.entry(2)]

        let outcome = await refresh(seeded, from: source, in: client)

        #expect(outcome == .added(new: 0, found: 1))
    }

    @Test
    func touchesUpdatedDate() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        var source = FakeSource()
        source.entries = [Self.entry(1), Self.entry(2, published: Self.read)]

        _ = await refresh(seeded, from: source, in: client)

        #expect(try reload(seeded.series, in: client).updatedDate == Self.read)
    }

    @Test
    func keepsUpdatedDate() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        let slug = try await client.writer.write { db in
            try Seed.chapter(1, origin: seeded.origin, in: db).slug
        }
        var source = FakeSource()
        source.entries = [Self.entry(1, slug: slug)]

        let outcome = await refresh(seeded, from: source, in: client)

        #expect(outcome == .unchanged)
        #expect(try reload(seeded.series, in: client).updatedDate == .distantPast)
    }

    @Test
    func failure() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        var source = FakeSource()
        source.failure = NetworkError.offline

        let outcome = await refresh(seeded, from: source, in: client)

        let origin = try reload(seeded.origin, in: client)
        guard case .failed = outcome else {
            Issue.record("expected failed, got \(outcome)")
            return
        }
        #expect(origin.fetchError != nil)
        #expect(origin.fetchAttemptedDate > .distantPast)
        #expect(origin.chaptersFetchedDate == .distantPast)
        #expect(try chapters(of: seeded.origin, in: client).isEmpty)
    }

    @Test
    func emptyClearsFailure() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        try await client.writer.write { db in
            var origin = seeded.origin
            origin.fetchError = "Offline"
            try origin.update(db)
        }

        let outcome = await refresh(seeded, from: FakeSource(), in: client)

        let origin = try reload(seeded.origin, in: client)
        #expect(outcome == .unchanged)
        #expect(origin.fetchError == nil)
        #expect(origin.chaptersFetchedDate > .distantPast)
        #expect(origin.fetchAttemptedDate == origin.chaptersFetchedDate)
    }

    @Test
    func revalidationUnchanged() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        var source = FakeSource()
        source.capabilities = [.revalidation]
        source.entries = [Self.entry(1)]

        let outcome = await refresh(seeded, from: source, in: client)

        #expect(outcome == .unchanged)
        #expect(try chapters(of: seeded.origin, in: client).isEmpty)
        #expect(try reload(seeded.origin, in: client).chaptersFetchedDate > .distantPast)
    }

    @Test
    func revalidationChanged() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        var source = FakeSource()
        source.capabilities = [.revalidation]
        source.revalidation = .changed([Self.entry(1)])

        let outcome = await refresh(seeded, from: source, in: client)

        #expect(outcome == .added(new: 0, found: 1))
        #expect(try chapters(of: seeded.origin, in: client).map(\.number) == [1])
    }

    @Test
    func reconcilesCollections() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        let rule = Rule.condition(
            RuleCondition(field: .unread, comparator: .atLeast, value: .number(1)))
        let collection = try await client.writer.write { db in
            try Seed.collection("Unread", rule: rule, in: db)
        }
        var source = FakeSource()
        source.entries = [Self.entry(1)]

        _ = await refresh(seeded, from: source, in: client)

        let members = try await client.reader.read { db in
            try SeriesCollectionRecord
                .filter(SeriesCollectionRecord.Columns.collectionId == collection.id!)
                .fetchAll(db)
                .map(\.seriesId)
        }
        #expect(members == [seeded.series.id!])
    }

    @Test
    func metadata() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        var source = FakeSource()
        source.detail = Self.detail()
        let refresh = Compositor.Refresh(
            database: client, registry: Compositor.Registry(sources: [source], database: client))

        let outcome = await refresh.metadata(
            source: source, seriesSlug: "tower", originId: seeded.origin.id!)

        #expect(outcome == .updated)
        try await client.reader.read { db in
            let metadata = try #require(
                try MetadataRecord.filter(MetadataRecord.Columns.seriesId == seeded.series.id!)
                    .fetchOne(db))
            #expect(metadata.synopsis == "A tower.")
            #expect(metadata.originId == seeded.origin.id)
            #expect(try Set(Self.titles(of: seeded.series, in: db)) == ["Tower", "Torre"])
            #expect(
                try CoverRecord.filter(CoverRecord.Columns.seriesId == seeded.series.id!).fetchAll(
                    db
                ).map(\.url)
                    == [URL(string: "https://example.test/c.jpg")!])
            #expect(try seeded.series.authors.fetchAll(db).map(\.name) == ["Ann"])
            #expect(try seeded.series.tags.fetchAll(db).map(\.displayName) == ["Action"])
        }
    }

    @Test
    func metadataAddOnly() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        var source = FakeSource()
        source.detail = Self.detail()
        let refresh = Compositor.Refresh(
            database: client, registry: Compositor.Registry(sources: [source], database: client))
        _ = await refresh.metadata(source: source, seriesSlug: "tower", originId: seeded.origin.id!)
        source.detail = Self.detail(title: "Spire", altTitles: [])

        _ = await refresh.metadata(source: source, seriesSlug: "tower", originId: seeded.origin.id!)

        let stored = try await client.reader.read { db in try Self.titles(of: seeded.series, in: db)
        }
        #expect(Set(stored) == ["Tower", "Torre", "Spire"])
    }

    @Test
    func metadataFailure() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seeded(in: client)
        var source = FakeSource()
        source.failure = NetworkError.offline
        let refresh = Compositor.Refresh(
            database: client, registry: Compositor.Registry(sources: [source], database: client))

        let outcome = await refresh.metadata(
            source: source, seriesSlug: "tower", originId: seeded.origin.id!)

        guard case .failed = outcome else {
            Issue.record("expected failed, got \(outcome)")
            return
        }
        #expect(try await client.reader.read { db in try MetadataRecord.fetchCount(db) } == 0)
    }

    nonisolated private static func titles(of series: SeriesRecord, in db: Database) throws
        -> [String]
    {
        try TitleRecord.filter(TitleRecord.Columns.seriesId == series.id!).fetchAll(db).map(\.value)
    }
}
