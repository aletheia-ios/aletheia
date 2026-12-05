//
//  DemoLibraryTests.swift
//  Tests
//
//  Created by Angelo Carasig on 20/10/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite("DemoLibrary")
final class DemoLibraryTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "demo-library-\(UUID())", directoryHint: .isDirectory)
    private static let calendar = Calendar.current

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    @Test
    func shift() async throws {
        let client = try DatabaseClient(inMemory: ())
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let read = Self.calendar.date(byAdding: .day, value: -10, to: now)!
        try await client.writer.write { db in
            let series = try Seed.series(in: db)
            var event = ReadingEventRecord(
                kind: .chapterCompleted, seriesId: series.id!, seriesTitle: "A",
                chapterNumber: 1, occurredDate: read)
            try event.insert(db)
            var session = ReadingSessionRecord(
                seriesId: series.id!, seriesTitle: "A", pagesRead: 5, chaptersRead: 1,
                startedDate: read, endedDate: read)
            try session.insert(db)
            try Seed.series(
                configure: {
                    $0.lastReadDate = .distantPast
                    $0.addedDate = .distantPast
                }, in: db)
            try Seed.series(configure: { $0.addedDate = read }, in: db)
        }

        try await client.writer.write { db in try DemoLibrary.shift(in: db, now: now) }

        let (moved, session, all) = try await client.reader.read { db in
            (
                try ReadingEventRecord.fetchOne(db)!, try ReadingSessionRecord.fetchOne(db)!,
                try SeriesRecord.fetchAll(db)
            )
        }
        #expect(Self.calendar.isDate(moved.occurredDate, inSameDayAs: now))
        #expect(moved.localDayKey == now.localDayKey)
        #expect(Self.calendar.isDate(session.endedDate, inSameDayAs: now))
        #expect(session.localDayKey == now.localDayKey)
        #expect(
            all.filter { $0.addedDate == .distantPast && $0.lastReadDate == .distantPast }.count
                == 2)
        let real = try #require(all.first { $0.addedDate != .distantPast })
        #expect(Self.calendar.isDate(real.addedDate, inSameDayAs: now))
        #expect(real.addedDate <= now)
    }

    @Test
    func scrub() async throws {
        let client = try DatabaseClient(inMemory: ())
        let scrubber = DemoScrubber(root: root)
        try await client.writer.write { db in
            var scanlator = ScanlatorRecord(id: nil, name: "Real Scans")
            try scanlator.insert(db)
        }

        try await client.writer.write { db in
            try DemoLibrary.scrubScanlators(in: db, with: scrubber)
        }

        let names = try await client.reader.read { db in
            try ScanlatorRecord.fetchAll(db).map(\.name)
        }
        #expect(names == [scrubber.group("Real Scans")])
    }

    @Test
    func scrubCollision() async throws {
        let client = try DatabaseClient(inMemory: ())
        let scrubber = DemoScrubber(root: root)
        let pooled = scrubber.group("Probe")
        try await client.writer.write { db in
            var first = ScanlatorRecord(id: nil, name: "Real Scans")
            try first.insert(db)
            var second = ScanlatorRecord(id: nil, name: pooled)
            try second.insert(db)
        }

        try await client.writer.write { db in
            try DemoLibrary.scrubScanlators(in: db, with: scrubber)
        }

        let names = try await client.reader.read { db in
            try ScanlatorRecord.fetchAll(db).map(\.name)
        }
        #expect(names.count == 2)
        #expect(Set(names).count == 2)
    }

    @Test
    func addPrivate() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let series = try Seed.series(in: db)
            var link = SeriesTrackerRecord(
                seriesId: series.id!, tracker: .mangaBaka, remoteId: 7012, remoteTitle: "A")
            try link.insert(db)
            let other = try Seed.series(in: db)
            var excluded = SeriesTrackerRecord(
                seriesId: other.id!, tracker: .mangaBaka, remoteId: 9, remoteTitle: "B")
            try excluded.insert(db)
        }

        try await client.writer.write { db in try DemoLibrary.addPrivate([7012], in: db) }

        let (collection, members) = try await client.reader.read { db in
            (try CollectionRecord.fetchOne(db)!, try SeriesCollectionRecord.fetchCount(db))
        }
        #expect(collection.name == DemoLibrary.privateName)
        #expect(collection.requiresFaceId)
        #expect(members == 1)
    }

    @Test
    func addBare() async throws {
        let client = try DatabaseClient(inMemory: ())

        try await client.writer.write { db in try DemoLibrary.addBare(in: db) }

        let (series, titles, origins) = try await client.reader.read { db in
            (
                try SeriesRecord.filter(SeriesRecord.Columns.inLibrary == true).fetchCount(db),
                try TitleRecord.fetchCount(db), try OriginRecord.fetchAll(db)
            )
        }
        #expect(series == 5)
        #expect(titles == 4)
        #expect(origins.count == 4)
        #expect(origins.filter(\.failing).count == 1)
    }

    @Test
    func clearReading() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let series = try Seed.series(in: db)
            var event = ReadingEventRecord(
                kind: .chapterCompleted, seriesId: series.id!, seriesTitle: "A",
                chapterNumber: 1, occurredDate: .now)
            try event.insert(db)
        }

        try await client.writer.write { db in try DemoLibrary.clearReading(in: db) }

        let events = try await client.reader.read { db in try ReadingEventRecord.fetchCount(db) }
        #expect(events == 0)
    }

    @Test
    func orient() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let linked = try Seed.series(title: "Linked", in: db)
            var link = SeriesTrackerRecord(
                seriesId: linked.id!, tracker: .mangaBaka, remoteId: 8545, remoteTitle: "A")
            try link.insert(db)
            try Seed.series(title: "Other", in: db)
        }

        try await client.writer.write { db in try DemoLibrary.orient([8545: .leftToRight], in: db) }

        let all = try await client.reader.read { db in try SeriesRecord.fetchAll(db) }
        #expect(all.filter { $0.orientation == .leftToRight }.count == 1)
        #expect(all.filter { $0.orientation == .unknown }.count == 1)
    }

    @Test
    func reusePrivate() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            var existing = CollectionRecord(name: DemoLibrary.privateName)
            try existing.insert(db)
            let series = try Seed.series(in: db)
            var link = SeriesTrackerRecord(
                seriesId: series.id!, tracker: .mangaBaka, remoteId: 7012, remoteTitle: "A")
            try link.insert(db)
        }

        try await client.writer.write { db in
            try DemoLibrary.addPrivate([7012], in: db)
            try DemoLibrary.addPrivate([7012], in: db)
        }

        let (collections, members) = try await client.reader.read { db in
            (try CollectionRecord.fetchAll(db), try SeriesCollectionRecord.fetchCount(db))
        }
        #expect(collections.count == 1)
        #expect(collections.first?.requiresFaceId == true)
        #expect(members == 1)
    }

    @Test
    func clearPending() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let series = try Seed.series(in: db)
            var link = SeriesTrackerRecord(
                seriesId: series.id!, tracker: .mangaBaka, remoteId: 7012, remoteTitle: "A")
            link.pendingProgress = 4
            link.pendingStatus = .reading
            try link.insert(db)
        }

        try await client.writer.write { db in try DemoLibrary.clearPending(in: db) }

        let links = try await client.reader.read { db in try SeriesTrackerRecord.fetchAll(db) }
        #expect(links.count == 1)
        #expect(links.first?.isDirty == false)
    }
}
