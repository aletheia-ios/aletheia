//
//  DetailsComposer+IdentityTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("DetailsComposer.Identity")
struct DetailsComposerIdentityTests {

    private typealias Identity = DetailsComposer.Identity

    private func merge(_ merged: SeriesRecord, into target: SeriesRecord, in client: DatabaseClient)
        throws
    {
        try client.writer.write { db in
            try Identity.merge(from: merged.id!, into: target.id!, in: db)
        }
    }

    private func progress(of origin: OriginRecord, in db: Database) throws -> [Double] {
        try ChapterRecord
            .filter(ChapterRecord.Columns.originId == origin.id!)
            .order(ChapterRecord.Columns.number)
            .fetchAll(db)
            .map(\.progress)
    }

    private func stored(_ series: SeriesRecord, in client: DatabaseClient) throws
        -> DetailsComposer.Stored
    {
        try client.reader.read { db in
            try Seed.stored(series.id!, registry: Seed.registry(client), in: db)
        }
    }

    @MainActor
    @Test
    func duplicateTitle() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(title: "Main", inLibrary: false, in: db)
            _ = try TitleRecord.findOrCreate(
                TitleRecord(id: nil, seriesId: series.id!, metadataId: nil, value: "Alt"), in: db)
            try Seed.series(title: "alt", in: db)
            return series
        }
        let identity = Identity(
            registry: Seed.registry(client),
            assets: Compositor.Assets(
                database: client, registry: Seed.registry(client), network: NetworkService()),
            database: client)

        identity.apply(try stored(series, in: client))

        #expect(identity.duplicates == 1)
    }

    @Test
    func duplicateOutsideLibrary() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(title: "Shared", in: db)
            try Seed.series(title: "Shared", inLibrary: false, in: db)
            return series
        }

        let stored = try stored(series, in: client)

        #expect(stored.duplicates == 0)
    }

    @Test
    func duplicateTracker() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(title: "One", in: db)
            let other = try Seed.series(title: "Two", in: db)
            for linked in [series, other] {
                var link = SeriesTrackerRecord(
                    seriesId: linked.id!, tracker: .anilist, remoteId: 7, remoteTitle: "",
                    remoteStatus: .planning)
                try link.insert(db)
            }
            return series
        }

        let stored = try stored(series, in: client)

        #expect(stored.duplicates == 1)
    }

    @Test
    func duplicateRenders() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in try Seed.series(title: "Shared", in: db) }
        let before = try stored(series, in: client)
        _ = try client.writer.write { db in try Seed.series(title: "Shared", in: db) }

        let after = try stored(series, in: client)

        #expect(after.duplicates == 1)
        #expect(!DetailsComposer.Stored.renders(same: before, to: after))
    }

    @Test
    func origins() throws {
        let client = try DatabaseClient(inMemory: ())
        let (target, merged, expected) = try client.writer.write { db in
            let source = try Seed.source(in: db)
            let target = try Seed.series(title: "Target", in: db)
            let merged = try Seed.series(title: "Merged", in: db)
            let first = try Seed.origin("t0", series: target, source: source, priority: 0, in: db)
            let second = try Seed.origin("t1", series: target, source: source, priority: 1, in: db)
            let fourth = try Seed.origin("m1", series: merged, source: source, priority: 1, in: db)
            let third = try Seed.origin("m0", series: merged, source: source, priority: 0, in: db)
            return (target, merged, [first.id, second.id, third.id, fourth.id])
        }

        try merge(merged, into: target, in: client)

        let origins = try client.reader.read { db in try target.origins.fetchAll(db) }
        #expect(origins.map(\.id) == expected)
        #expect(origins.map(\.priority) == [0, 1, 2, 3])
    }

    @Test
    func children() throws {
        let client = try DatabaseClient(inMemory: ())
        let (target, merged) = try client.writer.write { db in
            let target = try Seed.series(title: "Shared", in: db)
            let merged = try Seed.series(title: "Shared", in: db)
            _ = try TitleRecord.findOrCreate(
                TitleRecord(id: nil, seriesId: merged.id!, metadataId: nil, value: "Other"), in: db)

            for (series, url) in [
                (target, "https://a.test/1"), (merged, "https://a.test/1"),
                (merged, "https://a.test/2"),
            ] {
                var cover = CoverRecord(
                    id: nil, seriesId: series.id!, metadataId: nil, url: URL(string: url)!,
                    path: nil)
                try cover.insert(db)
            }

            for (series, supplier) in [(target, "anilist"), (merged, "anilist"), (merged, "mal")] {
                var metadata = MetadataRecord(
                    seriesId: series.id!, supplier: supplier, synopsis: "", classification: .Safe,
                    publication: .Ongoing)
                try metadata.insert(db)
            }
            return (target, merged)
        }

        try merge(merged, into: target, in: client)

        let (titles, covers, suppliers) = try client.reader.read { db in
            (
                try target.titles.fetchAll(db).map(\.value).sorted(),
                try target.covers.fetchAll(db).map(\.url.absoluteString).sorted(),
                try target.metadata.fetchAll(db).map(\.supplier).sorted()
            )
        }
        #expect(titles == ["Other", "Shared"])
        #expect(covers == ["https://a.test/1", "https://a.test/2"])
        #expect(suppliers == ["anilist", "mal"])
    }

    @Test
    func deletes() throws {
        let client = try DatabaseClient(inMemory: ())
        let (target, merged) = try client.writer.write { db in
            (try Seed.series(title: "Target", in: db), try Seed.series(title: "Merged", in: db))
        }

        try merge(merged, into: target, in: client)

        let (mergedRow, targetRow) = try client.reader.read { db in
            (
                try SeriesRecord.fetchOne(db, key: merged.id!.rawValue),
                try SeriesRecord.fetchOne(db, key: target.id!.rawValue)
            )
        }
        #expect(mergedRow == nil)
        #expect(targetRow != nil)
    }

    @Test
    func carriesPanelsAndHistory() throws {
        let client = try DatabaseClient(inMemory: ())
        let (target, merged) = try client.writer.write { db in
            let target = try Seed.series(title: "Target", in: db)
            let merged = try Seed.series(title: "Merged", in: db)
            var panel = PanelBookmarkRecord(
                seriesId: merged.id!, seriesTitle: "Merged", chapterNumber: 3, chapterTitle: "",
                index: 0, path: "")
            try panel.insert(db)
            let start = Date(timeIntervalSince1970: 1_700_000_000)
            var session = ReadingSessionRecord(
                seriesId: merged.id!, seriesTitle: "Merged", pagesRead: 20, chaptersRead: 1,
                startedDate: start, endedDate: start.addingTimeInterval(900))
            try session.insert(db)
            var event = ReadingEventRecord(
                kind: .chapterCompleted, seriesId: merged.id!, seriesTitle: "Merged",
                chapterNumber: 3,
                occurredDate: start.addingTimeInterval(600))
            try event.insert(db)
            return (target, merged)
        }

        try merge(merged, into: target, in: client)

        let (panels, history, kept) = try client.reader.read { db in
            (
                try PanelBookmarkRecord.fetchAll(db),
                try DetailsComposer.history(for: target.id!, in: db),
                try ReadingSessionRecord.fetchAll(db)
            )
        }
        #expect(panels.map(\.seriesId) == [target.id!])
        #expect(history.panels == 1)
        #expect(history.sessions == 1)
        #expect(history.seconds == 900)
        #expect(history.firstRead == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(kept.map(\.seriesId) == [merged.id!])
    }

    @Test
    func logsMerge() throws {
        let client = try DatabaseClient(inMemory: ())
        let (target, merged) = try client.writer.write { db in
            let target = try Seed.series(title: "Target", in: db)
            let merged = try Seed.series(title: "Merged", in: db)
            try SeriesEventRecord.record(.added, for: merged.id!, in: db)
            return (target, merged)
        }

        try merge(merged, into: target, in: client)

        let (logged, kept, lineage) = try client.reader.read { db in
            (
                try SeriesEventRecord.filter(SeriesEventRecord.Columns.seriesId == target.id!)
                    .fetchAll(db),
                try SeriesEventRecord.filter(SeriesEventRecord.Columns.seriesId == merged.id!)
                    .fetchAll(db),
                try SeriesEventRecord.lineage(of: target.id!, in: db)
            )
        }
        #expect(logged.map(\.kind) == [.merged])
        #expect(logged.first?.relatedId == merged.id)
        #expect(logged.first?.seriesTitle == "Target")
        #expect(kept.map(\.kind) == [.added])
        #expect(Set(lineage) == [target.id!, merged.id!])
    }

    @Test
    func search() throws {
        let client = try DatabaseClient(inMemory: ())
        let (target, merged) = try client.writer.write { db in
            (
                try Seed.series(title: "Target", in: db),
                try Seed.series(title: "Solo Leveling", in: db)
            )
        }

        try merge(merged, into: target, in: client)

        let found = try client.reader.read { db in
            try Int64.fetchAll(
                db,
                sql:
                    "SELECT rowid FROM \(SeriesFTS5View.databaseTableName) WHERE \(SeriesFTS5View.databaseTableName) MATCH ?",
                arguments: [FTS5Pattern(matchingAllPrefixesIn: "solo")])
        }
        #expect(found == [target.id!.rawValue])
    }

    @Test
    func collections() throws {
        let client = try DatabaseClient(inMemory: ())
        let (target, merged, collection) = try client.writer.write { db in
            let target = try Seed.series(title: "Target", in: db)
            let merged = try Seed.series(title: "Merged", in: db)
            let collection = try Seed.collection("Faves", in: db)
            try Seed.member(merged, of: collection, in: db)
            return (target, merged, collection)
        }

        try merge(merged, into: target, in: client)

        let ids = try client.reader.read { db in try target.collections.fetchAll(db).map(\.id) }
        #expect(ids == [collection.id])
    }

    @Test
    func readState() throws {
        let client = try DatabaseClient(inMemory: ())
        let (target, merged, kept, moved) = try client.writer.write { db in
            let source = try Seed.source(in: db)
            let target = try Seed.series(title: "Target", in: db)
            let merged = try Seed.series(title: "Merged", in: db)
            let kept = try Seed.origin("t", series: target, source: source, in: db)
            let moved = try Seed.origin("m", series: merged, source: source, in: db)
            for number in 1...4 {
                try Seed.chapter(Double(number), origin: kept, in: db)
                try Seed.chapter(
                    Double(number), origin: moved, progress: number <= 2 ? 1 : 0, in: db)
            }
            return (target, merged, kept, moved)
        }

        try merge(merged, into: target, in: client)

        let (keptProgress, movedProgress) = try client.reader.read { db in
            (try progress(of: kept, in: db), try progress(of: moved, in: db))
        }
        #expect(keptProgress == [1, 1, 0, 0])
        #expect(movedProgress == [1, 1, 0, 0])
    }

    @Test
    func rank() {
        let pools: [Int64: [String]] = [1: ["Something Else"], 2: ["Other", "Solo Leveling"]]

        let ranked = Identity.rank(own: ["solo  leveling!"], pools: pools)

        #expect(ranked.map(\.id.rawValue) == [2, 1])
        #expect(ranked.first?.score == 1)
    }

    @Test
    func rankEmpty() {
        let ranked = Identity.rank(own: [], pools: [1: ["Solo Leveling"]])

        #expect(ranked.isEmpty)
    }

    @MainActor
    @Test
    func attachFailure() async throws {
        let client = try DatabaseClient(inMemory: ())
        let held = try await client.writer.write { db in
            let series = try Seed.series(title: "Held", inLibrary: false, in: db)
            try Seed.origin(series: series, source: try Seed.source(in: db), in: db)
            return series
        }
        let stub = SeriesStub(slug: "origin", title: "Held", cover: nil)
        let composer = Seed.composer(.source(sourceSlug: "moe.test.source", stub: stub), in: client)
        composer.held = held.id

        await composer.attach(to: Int64.max)

        #expect(composer.failure != nil)
        #expect(composer.identity.failure == nil)
        #expect(composer.actionFailure == nil)
        #expect(composer.held == held.id)
    }

    private func entry(_ number: Double) -> ChapterEntry {
        ChapterEntry(
            slug: "b\(number)", title: "", number: number, language: .english,
            scanlator: "Group", url: Seed.url, publishedDate: .now)
    }

    private func readSeries(in client: DatabaseClient) throws -> SeriesRecord {
        try client.writer.write { db in
            let series = try Seed.series(title: "Tower", in: db)
            let origin = try Seed.origin(
                "a", series: series, source: try Seed.source("moe.a.source", in: db), in: db)
            for number in 1...192 {
                try Seed.chapter(
                    Double(number), origin: origin, progress: number <= 161 ? 1 : 0, in: db)
            }
            return series
        }
    }

    private func assertPropagated(_ series: SeriesRecord, in client: DatabaseClient) throws {
        try client.reader.read { db in
            let chapters = try ChapterRecord.fetchAll(
                db,
                sql: """
                    SELECT c.* FROM \(ChapterRecord.databaseTableName) c
                    JOIN \(OriginRecord.databaseTableName) o ON o.id = c.originId
                    WHERE o.seriesId = ?
                    """,
                arguments: [series.id!])
            #expect(chapters.count == 192 + 193)
            #expect(chapters.filter { $0.number <= 161 }.allSatisfy { $0.progress == 1 })
            #expect(chapters.filter { $0.number == 0.1 }.allSatisfy { $0.progress == 1 })
            #expect(chapters.filter { $0.number == 162 }.allSatisfy { $0.progress == 0 })

            let target = try ContinueTarget.resolve(for: [series.id!.rawValue], in: db)[
                series.id!.rawValue]
            #expect(target?.number == 162)
        }
    }

    @MainActor
    @Test
    func attachStoredPropagates() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try readSeries(in: client)
        var source = FakeSource(slug: "moe.b.source")
        source.detail = SeriesDetail(
            slug: "b", title: "Tower", altTitles: [], synopsis: "", url: Seed.url,
            classification: .Safe, publication: .Ongoing, covers: [], tags: [], authors: [])
        source.entries = ([0.1] + (1...192).map(Double.init)).map(entry)
        _ = try await client.writer.write { db in try Seed.source("moe.b.source", in: db) }
        let stub = SeriesStub(slug: "b", title: "Tower", cover: nil)
        let composer = Seed.composer(
            .source(sourceSlug: "moe.b.source", stub: stub), sources: [source], in: client)

        await composer.attach(to: series.id!.rawValue)

        try assertPropagated(series, in: client)
    }

    @MainActor
    @Test
    func attachHeldPropagates() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try readSeries(in: client)
        let held = try await client.writer.write { db in
            let held = try Seed.series(title: "Tower", inLibrary: false, in: db)
            let origin = try Seed.origin(
                "b", series: held, source: try Seed.source("moe.b.source", in: db), in: db)
            for number in [0.1] + (1...192).map(Double.init) {
                try Seed.chapter(number, origin: origin, in: db)
            }
            return held
        }
        let stub = SeriesStub(slug: "b", title: "Tower", cover: nil)
        let composer = Seed.composer(.source(sourceSlug: "moe.b.source", stub: stub), in: client)
        composer.held = held.id

        await composer.attach(to: series.id!.rawValue)

        try assertPropagated(series, in: client)
    }
}
