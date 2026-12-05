//
//  DetailsComposer+SeriesTests.swift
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
@Suite("DetailsComposer.Series")
struct DetailsComposerSeriesTests {

    private func model(for series: SeriesRecord, in client: DatabaseClient) throws
        -> DetailsComposer.Series
    {
        let registry = Seed.registry(client)
        let model = DetailsComposer.Series(
            registry: registry,
            assets: Compositor.Assets(
                database: client, registry: registry, network: NetworkService()),
            database: client,
            stub: nil,
            source: nil
        )
        let stored = try client.reader.read { db in
            try Seed.stored(series.id!, registry: registry, in: db)
        }
        model.apply(stored)
        return model
    }

    private func row(of series: SeriesRecord, in client: DatabaseClient) throws -> SeriesRecord {
        try #require(
            try client.reader.read { db in try SeriesRecord.fetchOne(db, key: series.id!.rawValue) }
        )
    }

    private func title(_ id: TitleRecord.ID, in client: DatabaseClient) throws -> String? {
        try client.reader.read { db in try TitleRecord.fetchOne(db, key: id.rawValue)?.value }
    }

    private nonisolated static func metadata(
        _ supplier: String, for series: SeriesRecord, in db: Database
    ) throws
        -> MetadataRecord
    {
        var row = MetadataRecord(
            seriesId: series.id!, supplier: supplier, synopsis: "Text",
            classification: .Safe, publication: .Ongoing)
        try row.insert(db)
        return row
    }

    @Test
    func cover() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, cover) = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            var cover = CoverRecord(
                id: nil, seriesId: series.id!, metadataId: nil, url: Seed.url, path: nil)
            try cover.insert(db)
            return (series, cover)
        }
        let model = try model(for: series, in: client)

        await model.prefer(cover: cover.id!.rawValue)

        #expect(try row(of: series, in: client).preferredCoverId == cover.id)
    }

    @Test
    func preferTitle() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, second) = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let second = try TitleRecord.findOrCreate(
                TitleRecord(id: nil, seriesId: series.id!, metadataId: nil, value: "Beta"), in: db)
            return (series, second)
        }
        let model = try model(for: series, in: client)

        await model.prefer(title: second.id!.rawValue)

        #expect(try row(of: series, in: client).preferredTitleId == second.id)
    }

    @Test
    func automaticTitle() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in try Seed.series(title: "Alpha", in: db) }
        let model = try model(for: series, in: client)

        await model.prefer(title: nil)

        #expect(try row(of: series, in: client).preferredTitleId == nil)
    }

    @Test
    func recase() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in try Seed.series(title: "Alpha", in: db) }
        let id = try #require(series.preferredTitleId)
        let model = try model(for: series, in: client)

        await model.recase(title: id.rawValue, to: "ALPHA")

        #expect(try title(id, in: client) == "ALPHA")
    }

    @Test
    func recaseRejected() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in try Seed.series(title: "Alpha", in: db) }
        let id = try #require(series.preferredTitleId)
        let model = try model(for: series, in: client)

        await model.recase(title: id.rawValue, to: "Alphas")

        #expect(try title(id, in: client) == "Alpha")
    }

    @Test
    func metadataPins() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, supplier) = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            return (series, try Self.metadata("moe.test.source:alpha", for: series, in: db))
        }
        let model = try model(for: series, in: client)

        await model.prefer(synopsis: supplier.id!.rawValue)
        await model.prefer(classification: supplier.id!.rawValue)
        await model.prefer(publication: supplier.id!.rawValue)

        let saved = try row(of: series, in: client)
        #expect(saved.preferredSynopsisId == supplier.id)
        #expect(saved.preferredClassificationId == supplier.id)
        #expect(saved.preferredPublicationId == supplier.id)
    }

    private nonisolated static func completed(
        _ series: SeriesRecord, chapter: Double, at date: Date, in db: Database
    ) throws {
        var event = ReadingEventRecord(
            kind: .chapterCompleted, seriesId: series.id!, seriesTitle: "Alpha",
            chapterNumber: chapter,
            occurredDate: date)
        try event.insert(db)
    }

    @Test
    func started() async throws {
        let added = Date(timeIntervalSince1970: 1_000_000)
        let read = Date(timeIntervalSince1970: 2_000_000)
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            let series = try Seed.series(
                title: "Alpha", configure: { $0.addedDate = added }, in: db)
            let origin = try Seed.origin(series: series, source: try Seed.source(in: db), in: db)
            try Seed.chapter(1, origin: origin, progress: 1, in: db)
            try Seed.chapter(2, origin: origin, in: db)
            try Self.completed(series, chapter: 1, at: read, in: db)
            var panel = PanelBookmarkRecord(
                seriesId: series.id!, seriesTitle: "Alpha", chapterNumber: 1, chapterTitle: "",
                index: 0, path: "", createdDate: read)
            try panel.insert(db)
            return series
        }

        let model = try model(for: series, in: client)

        #expect(model.addedDate == added)
        #expect(model.firstReadDate == read)
        #expect(model.finishedDate == nil)
        #expect(model.panelCount == 1)
        #expect(model.panelChapter == 1)
    }

    @Test
    func finished() async throws {
        let first = Date(timeIntervalSince1970: 1_000_000)
        let last = Date(timeIntervalSince1970: 3_000_000)
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            var series = try Seed.series(title: "Alpha", in: db)
            let origin = try Seed.origin(series: series, source: try Seed.source(in: db), in: db)
            try Seed.chapter(1, origin: origin, progress: 1, in: db)
            try Seed.chapter(2, origin: origin, progress: 1, in: db)
            var metadata = MetadataRecord(
                seriesId: series.id!, supplier: "s", synopsis: "", classification: .Safe,
                publication: .Completed)
            try metadata.insert(db)
            series.preferredPublicationId = metadata.id
            try series.update(db)
            try Self.completed(series, chapter: 1, at: first, in: db)
            try Self.completed(series, chapter: 2, at: last, in: db)
            return series
        }

        let model = try model(for: series, in: client)

        #expect(model.firstReadDate == first)
        #expect(model.finishedDate == last)
    }

    @Test
    func notStarted() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            try Seed.series(title: "Alpha", inLibrary: false, in: db)
        }

        let model = try model(for: series, in: client)

        #expect(model.addedDate == nil)
        #expect(model.firstReadDate == nil)
        #expect(model.finishedDate == nil)
        #expect(model.rereads == 0)
    }

    @Test(arguments: [
        (DetailsComposer.Series.Preference.cover(nil), "Couldn't Set Cover"),
        (.title(nil), "Couldn't Set Title"),
        (.synopsis(nil), "Couldn't Set Synopsis"),
        (.classification(nil), "Couldn't Set Rating"),
        (.publication(nil), "Couldn't Set Publication"),
    ])
    func fallback(preference: DetailsComposer.Series.Preference, title: String) {
        #expect(preference.fallback == title)
    }
}
