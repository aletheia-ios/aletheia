//
//  LibraryBackupBuilderTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("LibraryBackupBuilder")
struct LibraryBackupBuilderTests {

    private let readDate = Date(timeIntervalSince1970: 1_700_000_000)

    private func export(_ client: DatabaseClient) async throws -> LibraryBackup {
        try LibraryBackupCodec.decode(
            LibraryBackupCodec.encode(await LibraryBackupBuilder.build(database: client)))
    }

    @Test
    func onlyLibrary() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            try Seed.series(title: "Kept", in: db)
            try Seed.series(title: "Browsed", inLibrary: false, in: db)
        }

        let backup = try await export(client)

        #expect(backup.series.map(\.preferredTitle) == ["Kept"])
    }

    @Test
    func flattensLineage() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let kept = try Seed.series(title: "Kept", in: db)
            let gone = try Seed.series(title: "Gone", inLibrary: false, in: db)
            let rows:
                [(SeriesEventRecord.Kind, SeriesRecord.ID, String, SeriesRecord.ID?, Double)] = [
                    (.added, kept.id!, "Kept", nil, 300),
                    (.status, gone.id!, "Gone", nil, 100),
                    (.merged, kept.id!, "Kept", gone.id, 400),
                ]
            for (kind, id, title, related, seconds) in rows {
                var event = SeriesEventRecord(
                    kind: kind, seriesId: id, seriesTitle: title, status: .reading,
                    relatedId: related, occurredDate: Date(timeIntervalSince1970: seconds))
                try event.insert(db)
            }
        }

        let backup = try await export(client)

        let events = try #require(backup.series.first?.seriesEvents)
        #expect(events.map(\.kind) == ["status", "added", "merged"])
        #expect(events.map(\.seriesTitle) == ["Gone", "Kept", "Kept"])
        #expect(events.map(\.occurredDate) == [100, 300, 400])
    }

    @Test
    func flattensReading() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let kept = try Seed.series(title: "Kept", in: db)
            let gone = SeriesRecord.ID(rawValue: 999)
            for (series, seconds) in [(kept.id!, 200.0), (gone, 100.0)] {
                let start = Date(timeIntervalSince1970: seconds)
                var session = ReadingSessionRecord(
                    seriesId: series, seriesTitle: "", pagesRead: 5, chaptersRead: 1,
                    startedDate: start, endedDate: start.addingTimeInterval(60))
                try session.insert(db)
                var event = ReadingEventRecord(
                    kind: .chapterCompleted, seriesId: series, seriesTitle: "",
                    chapterNumber: seconds,
                    occurredDate: start)
                try event.insert(db)
            }
            var merged = SeriesEventRecord(
                kind: .merged, seriesId: kept.id!, seriesTitle: "Kept", status: .reading,
                relatedId: gone)
            try merged.insert(db)
        }

        let backup = try await export(client)

        let entry = try #require(backup.series.first)
        #expect(entry.readingSessions.map(\.startedDate) == [100, 200])
        #expect(entry.readingEvents.map(\.chapterNumber) == [100, 200])
    }

    @Test
    func progress() async throws {
        let client = try DatabaseClient(inMemory: ())
        let readDate = readDate
        try await client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(
                title: "Read", configure: { $0.lastReadDate = readDate }, in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            var chapter = try Seed.chapter(3, origin: origin, progress: 0.75, in: db)
            chapter.lastReadDate = readDate
            try chapter.update(db)
        }

        let entry = try #require(try await export(client).series.first)

        let chapter = try #require(entry.origins.first?.chapters.first)
        #expect(entry.lastReadDate == Int64(readDate.timeIntervalSince1970))
        #expect(chapter.number == 3)
        #expect(chapter.progress == 0.75)
        #expect(chapter.lastReadDate == Int64(readDate.timeIntervalSince1970))
    }

    @Test(arguments: ChapterNumbering.allCases)
    func showHalfChapters(numbering: ChapterNumbering) async throws {
        let client = try DatabaseClient(inMemory: ())
        _ = try await client.writer.write { db in
            try Seed.series(configure: { $0.numbering = numbering }, in: db)
        }

        let entry = try #require(try await export(client).series.first)

        #expect(entry.numbering == numbering.rawValue)
        #expect(entry.showHalfChapters == (numbering != .whole))
    }

    @Test
    func referencedSources() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let used = try Seed.source("moe.test.used", in: db)
            try Seed.source("moe.test.unused", in: db)
            let browsedOnly = try Seed.source("moe.test.browsed", in: db)

            let kept = try Seed.series(in: db)
            try Seed.origin(series: kept, source: used, in: db)
            let browsed = try Seed.series(inLibrary: false, in: db)
            try Seed.origin(series: browsed, source: browsedOnly, in: db)
        }

        let backup = try await export(client)

        #expect(backup.sources.map(\.slug) == ["moe.test.used"])
        #expect(backup.series.first?.origins.map(\.sourceSlug) == ["moe.test.used"])
    }

    @Test
    func sourceIdentityExported() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let native = try Seed.source("moe.test.native", in: db)
            var mihon = SourceRecord(mihon: 42, name: "Mihon", baseURL: Seed.url, referer: Seed.url)
            try mihon.insert(db)

            let nativeSeries = try Seed.series(title: "Native", in: db)
            try Seed.origin("native-origin", series: nativeSeries, source: native, in: db)
            let mihonSeries = try Seed.series(title: "Mihon", in: db)
            try Seed.origin("mihon-origin", series: mihonSeries, source: mihon, in: db)
        }

        let backup = try await export(client)
        let mihonEntry = try #require(backup.sources.first { $0.slug == "mihon-42" })
        let nativeEntry = try #require(backup.sources.first { $0.slug == "moe.test.native" })

        #expect(mihonEntry.hasEcosystem)
        #expect(mihonEntry.ecosystem == "mihon")
        #expect(mihonEntry.hasExternalID)
        #expect(mihonEntry.externalID == 42)
        #expect(nativeEntry.hasEcosystem)
        #expect(nativeEntry.ecosystem == "aletheia")
        #expect(nativeEntry.hasExternalID == false)
    }

    @Test
    func collections() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            var reading = try Seed.collection("Reading", in: db)
            reading.hideFromHome = true
            try reading.update(db)
            try Seed.collection("Empty", in: db)
            try Seed.member(Seed.series(in: db), of: reading, in: db)
        }

        let backup = try await export(client)

        #expect(backup.series.first?.collections == ["Reading"])
        #expect(backup.collectionSettings.map(\.name).sorted() == ["Empty", "Reading"])
        #expect(backup.collectionSettings.first { $0.name == "Reading" }?.hideFromHome == true)
    }

    @Test
    func disconnectedOriginSurvivesExport() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let series = try Seed.series(title: "Orphan", in: db)
            let origin = try Seed.origin("orphan", series: series, source: nil, in: db)
            try Seed.chapter(1, origin: origin, progress: 1, in: db)
        }

        let entry = try #require(try await export(client).series.first)

        #expect(entry.preferredTitle == "Orphan")
        #expect(entry.origins.map(\.seriesSlug) == ["orphan"])
        #expect(entry.origins.first?.sourceSlug == "")
        #expect(entry.origins.first?.chapters.first?.progress == 1)
    }

    @Test
    func subset() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let kept = try Seed.series(title: "Kept", in: db)
            let dropped = try Seed.series(title: "Dropped", in: db)
            var link = SeriesTrackerRecord(
                seriesId: kept.id!, tracker: .mangaBaka, remoteId: 8545, remoteTitle: "Kept")
            try link.insert(db)
            var other = SeriesTrackerRecord(
                seriesId: dropped.id!, tracker: .mangaBaka, remoteId: 1, remoteTitle: "Dropped")
            try other.insert(db)
        }

        let backup = try await LibraryBackupBuilder.build(database: client, only: [8545])

        #expect(backup.series.map(\.preferredTitle) == ["Kept"])
    }

    @Test
    func partialCollection() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let kept = try Seed.series(title: "Kept", in: db)
            let dropped = try Seed.series(title: "Dropped", in: db)
            var link = SeriesTrackerRecord(
                seriesId: kept.id!, tracker: .mangaBaka, remoteId: 8545, remoteTitle: "Kept")
            try link.insert(db)
            let whole = try Seed.collection("Whole", in: db)
            try Seed.member(kept, of: whole, in: db)
            let partial = try Seed.collection("Partial", in: db)
            try Seed.member(kept, of: partial, in: db)
            try Seed.member(dropped, of: partial, in: db)
        }

        let backup = try await LibraryBackupBuilder.build(database: client, only: [8545])

        #expect(backup.collectionSettings.map(\.name) == ["Whole"])
        #expect(backup.series.first?.collections == ["Whole"])
    }

    @Test
    func whole() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            try Seed.series(in: db)
            try Seed.series(in: db)
        }

        let backup = try await LibraryBackupBuilder.build(database: client)

        #expect(backup.series.count == 2)
    }

    @Test
    func summaryMatchesDecoded() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let reading = try Seed.collection("Reading", in: db)
            try Seed.collection("Empty", in: db)

            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            try Seed.chapter(1, origin: origin, in: db)
            try Seed.chapter(2, origin: origin, in: db)
            try Seed.member(series, of: reading, in: db)
        }

        let summary = try await LibraryBackupBuilder.summary(database: client)
        let decoded = LibraryBackupSummary(decoding: try await export(client))

        #expect(summary.seriesCount == decoded.seriesCount)
        #expect(summary.chapterCount == decoded.chapterCount)
        #expect(summary.collectionCount == decoded.collectionCount)
    }
}
