//
//  SeriesTrackerRecord+SyncTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("SeriesTrackerRecord+Sync")
struct SeriesTrackerRecordSyncTests {

    @discardableResult
    private func link(
        _ series: SeriesRecord,
        status: Status? = nil,
        remoteProgress: Int = 0,
        pendingProgress: Int? = nil,
        in db: Database
    ) throws -> SeriesTrackerRecord {
        var link = SeriesTrackerRecord(
            seriesId: series.id!, tracker: .anilist, remoteId: 1, remoteTitle: "",
            remoteStatus: status, remoteProgress: remoteProgress)
        link.pendingProgress = pendingProgress
        try link.insert(db)
        return link
    }

    private func reload(_ link: SeriesTrackerRecord, in db: Database) throws -> SeriesTrackerRecord
    {
        try #require(try SeriesTrackerRecord.fetchOne(db, key: link.id!.rawValue))
    }

    @Test
    func furthestAcrossOrigins() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let a = try Seed.origin("a", series: series, source: source, in: db)
            let b = try Seed.origin("b", series: series, source: nil, priority: 1, in: db)
            try Seed.chapter(50, origin: a, progress: 1, in: db)
            try Seed.chapter(52.5, origin: b, progress: 1, in: db)
            try Seed.chapter(53, origin: a, progress: 0.9, in: db)

            let furthest = try SeriesTrackerRecord.furthest(for: series.id!, in: db)

            #expect(furthest == 52)
        }
    }

    @Test
    func furthestNothingRead() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            try Seed.chapter(1, origin: Seed.origin(series: series, source: source, in: db), in: db)

            let furthest = try SeriesTrackerRecord.furthest(for: series.id!, in: db)

            #expect(furthest == 0)
        }
    }

    @Test
    func enqueueAdvances() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            try Seed.chapter(
                5, origin: Seed.origin(series: series, source: source, in: db), progress: 1, in: db)
            let live = try link(series, status: .reading, in: db)

            try SeriesTrackerRecord.enqueue(for: series.id!, in: db)

            #expect(try reload(live, in: db).pendingProgress == 5)
        }
    }

    @Test
    func enqueueSkipsInert() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            try Seed.chapter(
                5, origin: Seed.origin(series: series, source: source, in: db), progress: 1, in: db)
            let inert = try link(series, status: .completed, in: db)

            try SeriesTrackerRecord.enqueue(for: series.id!, status: .reading, in: db)

            let stored = try reload(inert, in: db)
            #expect(stored.pendingProgress == nil)
            #expect(stored.pendingStatus == nil)
        }
    }

    @Test
    func enqueueNeverLowers() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            try Seed.chapter(
                5, origin: Seed.origin(series: series, source: source, in: db), progress: 1, in: db)
            let ahead = try link(series, status: .reading, pendingProgress: 10, in: db)

            try SeriesTrackerRecord.enqueue(for: series.id!, in: db)

            #expect(try reload(ahead, in: db).pendingProgress == 10)
        }
    }

    @Test
    func enqueueCaughtUp() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            try Seed.chapter(
                5, origin: Seed.origin(series: series, source: source, in: db), progress: 1, in: db)
            let synced = try link(series, status: .reading, remoteProgress: 5, in: db)

            try SeriesTrackerRecord.enqueue(for: series.id!, status: .reading, in: db)

            let stored = try reload(synced, in: db)
            #expect(stored.pendingProgress == nil)
            #expect(stored.pendingStatus == nil)
        }
    }
}
