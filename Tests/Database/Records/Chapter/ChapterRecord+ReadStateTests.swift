//
//  ChapterRecord+ReadStateTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("ChapterRecord+ReadState")
struct ChapterRecordReadStateTests {

    private func progress(of chapter: ChapterRecord, in db: Database) throws -> Double {
        try #require(try ChapterRecord.fetchOne(db, key: chapter.id!.rawValue)).progress
    }

    @Test
    func reachesEveryOrigin() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let a = try Seed.origin("a", series: series, source: source, in: db)
            let b = try Seed.origin("b", series: series, source: nil, priority: 1, in: db)
            let onA = try Seed.chapter(5, origin: a, in: db)
            let onB = try Seed.chapter(5, origin: b, in: db)
            let other = try Seed.chapter(6, origin: a, in: db)

            try ChapterRecord.apply(progress: 1, toNumbers: [5], in: series.id!, db: db)

            #expect(try progress(of: onA, in: db) == 1)
            #expect(try progress(of: onB, in: db) == 1)
            #expect(try progress(of: other, in: db) == 0)
        }
    }

    @Test
    func scopedToSeries() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let other = try Seed.series(in: db)
            try Seed.chapter(
                5, origin: Seed.origin("a", series: series, source: source, in: db), in: db)
            let elsewhere = try Seed.chapter(
                5, origin: Seed.origin("b", series: other, source: source, in: db), in: db)

            try ChapterRecord.apply(progress: 1, toNumbers: [5], in: series.id!, db: db)

            #expect(try progress(of: elsewhere, in: db) == 0)
        }
    }

    @Test(arguments: [
        (true, 0.8),
        (false, 0.5),
    ])
    func monotonic(monotonic: Bool, expected: Double) throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            let chapter = try Seed.chapter(5, origin: origin, progress: 0.8, in: db)

            try ChapterRecord.apply(
                progress: 0.5, toNumbers: [5], in: series.id!, monotonic: monotonic, db: db)

            #expect(try progress(of: chapter, in: db) == expected)
        }
    }

    @Test
    func readDateOnly() throws {
        let client = try DatabaseClient(inMemory: ())
        let date = Date(timeIntervalSince1970: 1_000_000)
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            let chapter = try Seed.chapter(5, origin: origin, progress: 0.4, in: db)

            try ChapterRecord.apply(readDate: date, toNumbers: [5], in: series.id!, db: db)

            let stored = try #require(try ChapterRecord.fetchOne(db, key: chapter.id!.rawValue))
            #expect(stored.lastReadDate == date)
            #expect(stored.progress == 0.4)
        }
    }
}
