//
//  RichfulEntryViewTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("RichfulEntryView")
struct RichfulEntryViewTests {

    @Test
    func counts() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let live = try Seed.source("live", in: db)
            let dead = try Seed.source("dead", disabled: true, in: db)
            let series = try Seed.series(configure: { $0.numbering = .whole }, in: db)
            let a = try Seed.origin("a", series: series, source: live, priority: 0, in: db)
            let b = try Seed.origin("b", series: series, source: live, priority: 1, in: db)
            let c = try Seed.origin("c", series: series, source: dead, priority: 2, in: db)
            try Seed.chapter(1, origin: a, progress: 1, in: db)
            try Seed.chapter(1, origin: b, in: db)
            try Seed.chapter(2, origin: a, in: db)
            try Seed.chapter(2.5, origin: a, in: db)
            try Seed.chapter(3, origin: c, in: db)

            let row = try #require(
                try RichfulEntryView.filter(
                    RichfulEntryView.Columns.seriesId == series.id!.rawValue
                ).fetchOne(db))

            #expect(row.unreadCount == 1)
            #expect(row.readChapterCount == 1)
            #expect(row.totalChapterCount == 2)
            #expect(row.lastReadChapterNumber == 1)
        }
    }

    @Test
    func oneRowPerSeries() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            try Seed.origin("a", series: series, source: source, priority: 0, in: db)
            try Seed.origin("b", series: series, source: source, priority: 0, in: db)

            let count =
                try RichfulEntryView
                .filter(RichfulEntryView.Columns.seriesId == series.id!.rawValue)
                .fetchCount(db)

            #expect(count == 1)
        }
    }
}
