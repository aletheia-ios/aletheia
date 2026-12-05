//
//  SeriesRecord+ReadStateTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("SeriesRecord+ReadState")
struct SeriesRecordReadStateTests {

    @Test(arguments: [Status.planning, .paused, .dropped, .reading])
    func movesToReading(from status: Status) throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(configure: { $0.status = status }, in: db)

            try SeriesRecord.markRead(series.id!, at: .now, db: db)

            #expect(try SeriesRecord.fetchOne(db, key: series.id!.rawValue)?.status == .reading)
        }
    }

    @Test(arguments: [Status.planning, .paused, .dropped])
    func logsPromotion(from status: Status) throws {
        let client = try DatabaseClient(inMemory: ())
        let date = Date(timeIntervalSince1970: 1_000_000)
        try client.writer.write { db in
            let series = try Seed.series(configure: { $0.status = status }, in: db)

            try SeriesRecord.markRead(series.id!, at: date, db: db)
            try SeriesRecord.markRead(series.id!, at: date.addingTimeInterval(60), db: db)

            let events = try SeriesEventRecord.fetchAll(db)
            #expect(events.map(\.kind) == [.status])
            #expect(events.map(\.status) == [.reading])
            #expect(events.map(\.occurredDate) == [date])
        }
    }

    @Test(arguments: [Status.reading, .completed])
    func logsNothing(from status: Status) throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(configure: { $0.status = status }, in: db)

            try SeriesRecord.markRead(series.id!, at: .now, db: db)

            #expect(try SeriesEventRecord.fetchCount(db) == 0)
        }
    }

    @Test
    func keepsCompleted() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(configure: { $0.status = .completed }, in: db)

            try SeriesRecord.markRead(series.id!, at: .now, db: db)

            #expect(try SeriesRecord.fetchOne(db, key: series.id!.rawValue)?.status == .completed)
        }
    }

    @Test(arguments: [Status.completed, .reading])
    func stampsDate(status: Status) throws {
        let client = try DatabaseClient(inMemory: ())
        let date = Date(timeIntervalSince1970: 1_000_000)
        try client.writer.write { db in
            let series = try Seed.series(
                inLibrary: false, configure: { $0.status = status }, in: db)

            try SeriesRecord.markRead(series.id!, at: date, db: db)

            #expect(try SeriesRecord.fetchOne(db, key: series.id!.rawValue)?.lastReadDate == date)
        }
    }

    @Test
    func queuesTracker() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(in: db)
            var link = SeriesTrackerRecord(
                seriesId: series.id!, tracker: .anilist, remoteId: 1, remoteTitle: "",
                remoteStatus: .planning)
            try link.insert(db)

            try SeriesRecord.markRead(series.id!, at: .now, db: db)

            #expect(
                try SeriesTrackerRecord.fetchOne(db, key: link.id!.rawValue)?.pendingStatus
                    == .reading)
        }
    }
}
