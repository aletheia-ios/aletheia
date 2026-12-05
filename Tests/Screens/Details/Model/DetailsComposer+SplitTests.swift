//
//  DetailsComposer+SplitTests.swift
//  Tests
//
//  Created by Angelo Carasig on 3/10/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("DetailsComposer.Split")
struct DetailsComposerSplitTests {

    private typealias Split = DetailsComposer.Split

    private struct Fixture {
        let series: SeriesRecord
        let split: OriginRecord
        let kept: OriginRecord
        let splitMetadata: MetadataRecord
        let keptMetadata: MetadataRecord
    }

    private func fixture(in db: Database) throws -> Fixture {
        let source = try Seed.source(in: db)
        let series = try Seed.series(title: "Original", in: db)
        let kept = try Seed.origin("r", series: series, source: source, priority: 0, in: db)
        let split = try Seed.origin("x", series: series, source: source, priority: 1, in: db)
        return Fixture(
            series: series,
            split: split,
            kept: kept,
            splitMetadata: try metadata(for: split, in: db),
            keptMetadata: try metadata(for: kept, in: db)
        )
    }

    private func metadata(for origin: OriginRecord, in db: Database) throws -> MetadataRecord {
        var metadata = MetadataRecord(
            seriesId: origin.seriesId, originId: origin.id,
            supplier: MetadataRecord.supplier(source: "moe.test.source", origin: origin.slug),
            synopsis: origin.slug, classification: .Safe, publication: .Ongoing)
        try metadata.insert(db)
        return metadata
    }

    private func title(
        _ value: String, on series: SeriesRecord, from metadata: MetadataRecord?, in db: Database
    )
        throws
    {
        _ = try TitleRecord.findOrCreate(
            TitleRecord(id: nil, seriesId: series.id!, metadataId: metadata?.id, value: value),
            in: db)
    }

    private func supply(_ origin: OriginRecord, titles: [String] = [], tags: [String] = [])
        -> Split.Supply
    {
        Split.Supply(
            owner: .origin(origin.id!), titles: titles, covers: [], tags: tags, authors: [])
    }

    private func detail(_ title: String, altTitles: [String] = [], tags: [String] = [])
        -> SeriesDetail
    {
        SeriesDetail(
            slug: "x", title: title, altTitles: altTitles, synopsis: "fresh", url: Seed.url,
            classification: .Safe, publication: .Ongoing, covers: [], tags: tags, authors: [])
    }

    private func titles(of id: SeriesRecord.ID, in db: Database) throws -> [String] {
        try TitleRecord
            .filter(TitleRecord.Columns.seriesId == id)
            .fetchAll(db)
            .map(\.value)
            .sorted()
    }

    private func matches(_ text: String, in db: Database) throws -> [Int64] {
        try Int64.fetchAll(
            db,
            sql:
                "SELECT rowid FROM \(SeriesFTS5View.databaseTableName) WHERE \(SeriesFTS5View.databaseTableName) MATCH ?",
            arguments: [FTS5Pattern(matchingAllPrefixesIn: text)])
    }

    private func tags(of id: SeriesRecord.ID, in db: Database) throws -> [String] {
        try String.fetchAll(
            db,
            sql: """
                SELECT t.displayName FROM tag t
                JOIN series_tag st ON st.tagId = t.id
                WHERE st.seriesId = ?
                ORDER BY t.displayName
                """,
            arguments: [id])
    }

    @Test
    func sharedTitle() throws {
        let client = try DatabaseClient(inMemory: ())
        let fixture = try client.writer.write { db in
            let fixture = try self.fixture(in: db)
            try title("Shared", on: fixture.series, from: fixture.splitMetadata, in: db)
            return fixture
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: "moe.test.source",
            detail: detail("Shared"), others: [supply(fixture.kept, titles: ["shared"])],
            unchecked: [])

        let id = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let (original, owner, created) = try client.reader.read { db in
            (
                try titles(of: fixture.series.id!, in: db),
                try TitleRecord
                    .filter(TitleRecord.Columns.seriesId == fixture.series.id!)
                    .filter(TitleRecord.Columns.value == "Shared")
                    .fetchOne(db)?.metadataId,
                try titles(of: id, in: db)
            )
        }
        #expect(original == ["Original", "Shared"])
        #expect(owner == fixture.keptMetadata.id)
        #expect(created == ["Shared"])
    }

    @Test
    func movingTitle() throws {
        let client = try DatabaseClient(inMemory: ())
        let fixture = try client.writer.write { db in
            let fixture = try self.fixture(in: db)
            try title("Only X", on: fixture.series, from: fixture.splitMetadata, in: db)
            return fixture
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: "moe.test.source", detail: detail("Only X"),
            others: [supply(fixture.kept, titles: ["Original"])], unchecked: [])

        let id = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let (original, created) = try client.reader.read { db in
            (try titles(of: fixture.series.id!, in: db), try titles(of: id, in: db))
        }
        #expect(original == ["Original"])
        #expect(created == ["Only X"])
    }

    @Test
    func logsSplit() throws {
        let client = try DatabaseClient(inMemory: ())
        let fixture = try client.writer.write { db in
            let fixture = try self.fixture(in: db)
            try title("Only X", on: fixture.series, from: fixture.splitMetadata, in: db)
            return fixture
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: "moe.test.source", detail: detail("Only X"),
            others: [supply(fixture.kept, titles: ["Original"])], unchecked: [])

        let id = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let logged = try client.reader.read { db in
            try SeriesEventRecord.filter(SeriesEventRecord.Columns.seriesId == id).fetchAll(db)
        }
        #expect(logged.map(\.kind) == [.split])
        #expect(logged.first?.relatedId == fixture.series.id)
        #expect(logged.first?.seriesTitle == "Only X")
    }

    @Test
    func uncheckedOrigin() throws {
        let client = try DatabaseClient(inMemory: ())
        let (fixture, disconnected) = try client.writer.write { db in
            let fixture = try self.fixture(in: db)
            let disconnected = try Seed.origin(
                "d", series: fixture.series, source: nil, priority: 2, in: db)
            try title(
                "From D", on: fixture.series, from: try metadata(for: disconnected, in: db), in: db)
            return (fixture, disconnected)
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: "moe.test.source", detail: detail("X"),
            others: [supply(fixture.kept)], unchecked: ["D"])

        _ = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let (original, origins) = try client.reader.read { db in
            (
                try titles(of: fixture.series.id!, in: db),
                try fixture.series.origins.fetchAll(db).map(\.id)
            )
        }
        #expect(original.contains("From D"))
        #expect(origins == [fixture.kept.id, disconnected.id])
    }

    @Test
    func trackerTitle() throws {
        let client = try DatabaseClient(inMemory: ())
        let fixture = try client.writer.write { db in
            let fixture = try self.fixture(in: db)
            var link = SeriesTrackerRecord(
                seriesId: fixture.series.id!, tracker: .anilist, remoteId: 1, remoteTitle: "T")
            try link.insert(db)
            var entry = TrackerEntry(remoteId: 1, title: "From AniList")
            entry.titles = ["From AniList"]
            try TrackerSyncer.absorb(
                entry, tracker: .anilist, series: fixture.series.id!, link: link.id, in: db)
            return fixture
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: "moe.test.source", detail: detail("X"),
            others: [supply(fixture.kept)], unchecked: ["AniList"])

        _ = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let original = try client.reader.read { db in try titles(of: fixture.series.id!, in: db) }
        #expect(original.contains("From AniList"))
    }

    @Test(arguments: [true, false])
    func tags(checked: Bool) throws {
        let client = try DatabaseClient(inMemory: ())
        let fixture = try client.writer.write { db in
            let fixture = try self.fixture(in: db)
            try TagRecord.attach("Comedy", to: fixture.series.id!, in: db)
            try TagRecord.attach("Romance", to: fixture.series.id!, in: db)
            return fixture
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: "moe.test.source",
            detail: detail("X", tags: ["Comedy", "Romance"]),
            others: [supply(fixture.kept, tags: ["romance"])], unchecked: checked ? [] : ["D"])

        let id = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let (original, created) = try client.reader.read { db in
            (try tags(of: fixture.series.id!, in: db), try tags(of: id, in: db))
        }
        #expect(original == (checked ? ["Romance"] : ["Comedy", "Romance"]))
        #expect(created == ["Comedy", "Romance"])
    }

    @Test
    func progress() throws {
        let client = try DatabaseClient(inMemory: ())
        let fixture = try client.writer.write { db in
            let fixture = try self.fixture(in: db)
            try Seed.chapter(40, origin: fixture.kept, progress: 1, in: db)
            for number in 38...42 {
                try Seed.chapter(Double(number), origin: fixture.split, in: db)
            }
            return fixture
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: nil, detail: nil, others: [], unchecked: [])

        let id = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let (read, status) = try client.reader.read { db in
            (
                try ChapterRecord
                    .filter(ChapterRecord.Columns.originId == fixture.split.id!)
                    .order(ChapterRecord.Columns.number)
                    .fetchAll(db)
                    .map { $0.progress >= 1 },
                try SeriesRecord.fetchOne(db, key: id.rawValue)?.status
            )
        }
        #expect(read == [true, true, true, false, false])
        #expect(status == .reading)
    }

    @Test
    func freshSeries() throws {
        let client = try DatabaseClient(inMemory: ())
        let (fixture, chapter) = try client.writer.write { db in
            let fixture = try self.fixture(in: db)
            try Seed.member(fixture.series, of: try Seed.collection("Favourites", in: db), in: db)
            var link = SeriesTrackerRecord(
                seriesId: fixture.series.id!, tracker: .anilist, remoteId: 1, remoteTitle: "T")
            try link.insert(db)
            let chapter = try Seed.chapter(1, origin: fixture.split, path: "downloads/1", in: db)
            return (fixture, chapter)
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: "moe.test.source", detail: detail("X"),
            others: [supply(fixture.kept)], unchecked: [])

        let id = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let state = try client.reader.read { db in
            (
                series: try SeriesRecord.fetchOne(db, key: id.rawValue),
                collections:
                    try SeriesCollectionRecord
                    .filter(SeriesCollectionRecord.Columns.seriesId == id).fetchCount(db),
                trackers:
                    try SeriesTrackerRecord
                    .filter(SeriesTrackerRecord.Columns.seriesId == id).fetchCount(db),
                languages:
                    try SeriesLanguagePriorityRecord
                    .filter(SeriesLanguagePriorityRecord.Columns.seriesId == id).fetchCount(db),
                origin: try OriginRecord.fetchOne(db, key: fixture.split.id!.rawValue),
                chapter: try ChapterRecord.fetchOne(db, key: chapter.id!.rawValue)
            )
        }
        #expect(state.series?.inLibrary == true)
        #expect(state.series?.status == .planning)
        #expect(state.collections == 0)
        #expect(state.trackers == 0)
        #expect(state.languages == LanguageCode.defaultPriority.count)
        #expect(state.origin?.seriesId == id)
        #expect(state.origin?.priority == 0)
        #expect(state.chapter?.path == "downloads/1")
    }

    @Test
    func primary() throws {
        let client = try DatabaseClient(inMemory: ())
        let fixture = try client.writer.write { db in
            let source = try Seed.source(in: db)
            var series = try Seed.series(in: db)
            let split = try Seed.origin("x", series: series, source: source, priority: 0, in: db)
            let kept = try Seed.origin("r", series: series, source: source, priority: 1, in: db)
            let splitMetadata = try metadata(for: split, in: db)
            let keptMetadata = try metadata(for: kept, in: db)
            try title("R", on: series, from: keptMetadata, in: db)
            let pinned = try TitleRecord.findOrCreate(
                TitleRecord(
                    id: nil, seriesId: series.id!, metadataId: splitMetadata.id, value: "X"),
                in: db)
            series.preferredTitleId = pinned.id
            series.preferredSynopsisId = splitMetadata.id
            try series.update(db)
            return Fixture(
                series: series, split: split, kept: kept, splitMetadata: splitMetadata,
                keptMetadata: keptMetadata)
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: "moe.test.source", detail: detail("X"),
            others: [supply(fixture.kept)], unchecked: [])

        _ = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let (series, kept) = try client.reader.read { db in
            (
                try SeriesRecord.fetchOne(db, key: fixture.series.id!.rawValue),
                try OriginRecord.fetchOne(db, key: fixture.kept.id!.rawValue)
            )
        }
        #expect(kept?.priority == 0)
        #expect(series?.preferredTitleId == nil)
        #expect(series?.preferredSynopsisId == nil)
    }

    @Test
    func search() throws {
        let client = try DatabaseClient(inMemory: ())
        let fixture = try client.writer.write { db in
            let fixture = try self.fixture(in: db)
            try title("Solo Leveling", on: fixture.series, from: fixture.splitMetadata, in: db)
            return fixture
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: nil, detail: nil,
            others: [supply(fixture.kept, titles: ["Original"])], unchecked: [])

        let id = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let (solo, original) = try client.reader.read { db in
            (try matches("solo", in: db), try matches("original", in: db))
        }
        #expect(solo == [id.rawValue])
        #expect(original == [fixture.series.id!.rawValue])
    }

    @Test
    func originalKeepsTitle() throws {
        let client = try DatabaseClient(inMemory: ())
        let fixture = try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let kept = try Seed.origin("r", series: series, source: source, priority: 0, in: db)
            let split = try Seed.origin("x", series: series, source: source, priority: 1, in: db)
            let splitMetadata = try metadata(for: split, in: db)
            try title("First", on: series, from: splitMetadata, in: db)
            try title("Second", on: series, from: splitMetadata, in: db)
            return Fixture(
                series: series, split: split, kept: kept, splitMetadata: splitMetadata,
                keptMetadata: try metadata(for: kept, in: db))
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: nil, detail: nil, others: [],
            unchecked: ["R"])

        let id = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let (original, created) = try client.reader.read { db in
            (try titles(of: fixture.series.id!, in: db), try titles(of: id, in: db))
        }
        #expect(original == ["First"])
        #expect(created == ["First", "Second"])
    }

    @Test
    func newSeriesKeepsTitle() throws {
        let client = try DatabaseClient(inMemory: ())
        let fixture = try client.writer.write { db in try self.fixture(in: db) }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: nil, detail: nil,
            others: [supply(fixture.kept, titles: ["Original"])], unchecked: [])

        let id = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let (created, pinned) = try client.reader.read { db in
            (
                try titles(of: id, in: db),
                try SeriesRecord.fetchOne(db, key: id.rawValue)?.preferredTitleId
            )
        }
        #expect(created == ["Original"])
        #expect(pinned != nil)
    }

    @Test
    func unreachable() throws {
        let client = try DatabaseClient(inMemory: ())
        let fixture = try client.writer.write { db in
            let fixture = try self.fixture(in: db)
            try title("Only X", on: fixture.series, from: fixture.splitMetadata, in: db)
            return fixture
        }
        let split = Split(
            originId: fixture.split.id!, sourceSlug: "moe.test.source", detail: nil,
            others: [supply(fixture.kept)], unchecked: [])

        let id = try client.writer.write { db in
            try Split.commit(split, from: fixture.series.id!, in: db)
        }

        let (metadata, series, created) = try client.reader.read { db in
            (
                try MetadataRecord.fetchOne(db, key: fixture.splitMetadata.id!.rawValue),
                try SeriesRecord.fetchOne(db, key: id.rawValue),
                try titles(of: id, in: db)
            )
        }
        #expect(metadata?.seriesId == id)
        #expect(series?.preferredSynopsisId == fixture.splitMetadata.id)
        #expect(created == ["Only X"])
    }
}
