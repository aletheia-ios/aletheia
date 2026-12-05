//
//  ContinueTargetTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("ContinueTarget")
struct ContinueTargetTests {

    @Test
    func resumesLatestPartial() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            var older = try Seed.chapter(1, origin: origin, progress: 0.3, in: db)
            var newer = try Seed.chapter(2, origin: origin, progress: 0.5, in: db)
            try Seed.chapter(3, origin: origin, in: db)
            older.lastReadDate = Date(timeIntervalSince1970: 1_000)
            newer.lastReadDate = Date(timeIntervalSince1970: 2_000)
            try older.update(db)
            try newer.update(db)

            let targets = try ContinueTarget.resolve(for: [series.id!.rawValue], in: db)

            #expect(
                targets[series.id!.rawValue]
                    == .resume(chapterId: newer.id!, number: 2, progress: 0.5))
        }
    }

    @Test
    func startsLowestUnread() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            try Seed.chapter(1, origin: origin, progress: 1, in: db)
            try Seed.chapter(3, origin: origin, in: db)
            let next = try Seed.chapter(2, origin: origin, in: db)

            let targets = try ContinueTarget.resolve(for: [series.id!.rawValue], in: db)

            #expect(targets[series.id!.rawValue] == .start(chapterId: next.id!, number: 2))
        }
    }

    @Test
    func talliesMatchRichful() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let first = try Seed.origin(
                "first", series: series, source: source, priority: 0, in: db)
            let second = try Seed.origin(
                "second", series: series, source: source, priority: 1, in: db)
            try Seed.chapter(1, origin: first, progress: 1, in: db)
            try Seed.chapter(2, origin: first, progress: 1, in: db)
            try Seed.chapter(3, origin: first, in: db)
            try Seed.chapter(3, origin: second, in: db)
            try Seed.chapter(4, origin: second, in: db)
            let id = series.id!.rawValue

            let tally = try ContinueTarget.tallied(for: [id], in: db).tallies[id]

            let rich = try RichfulEntryView.filter(RichfulEntryView.Columns.seriesId == id)
                .fetchOne(db)
            #expect(tally == ContinueTarget.Tally(total: 4, read: 2))
            #expect(tally?.total == rich?.totalChapterCount)
            #expect(tally?.read == rich?.readChapterCount)
        }
    }

    @Test
    func noneWhenAllRead() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            try Seed.chapter(1, origin: origin, progress: 1, in: db)
            try Seed.chapter(2, origin: origin, progress: 1, in: db)

            let targets = try ContinueTarget.resolve(for: [series.id!.rawValue], in: db)

            #expect(targets[series.id!.rawValue] == nil)
        }
    }

    private func candidate(
        _ id: Int64,
        number: Double? = nil,
        progress: Double = 0,
        read seconds: TimeInterval? = nil,
        canRead: Bool = true
    ) -> ContinueTarget.Candidate {
        ContinueTarget.Candidate(
            chapterId: id, number: number ?? Double(id), progress: progress,
            lastReadDate: seconds.map { Date(timeIntervalSince1970: $0) }, canRead: canRead)
    }

    private func id(_ raw: Int64) -> ChapterRecord.ID {
        ChapterRecord.ID(rawValue: raw)
    }

    @Test
    func pickLatestPartial() {
        let candidates = [
            candidate(1, progress: 0.2, read: 3_000),
            candidate(2, progress: 0.4, read: 1_000),
            candidate(3, progress: 0.6, read: 5_000),
            candidate(4),
        ]

        let target = ContinueTarget.pick(candidates)

        #expect(target == .resume(chapterId: id(3), number: 3, progress: 0.6))
    }

    @Test
    func pickLowestUnfinished() {
        let candidates = [
            candidate(5), candidate(1, progress: 1), candidate(3), candidate(2, progress: 1),
        ]

        let target = ContinueTarget.pick(candidates)

        #expect(target == .start(chapterId: id(3), number: 3))
    }

    @Test
    func pickNoneWhenFinished() {
        #expect(ContinueTarget.pick([candidate(1, progress: 1), candidate(2, progress: 1)]) == nil)
        #expect(ContinueTarget.pick([]) == nil)
    }

    @Test
    func pickSkipsUnreadable() {
        let candidates = [
            candidate(1, progress: 0.5, read: 9_000, canRead: false),
            candidate(2, progress: 0.3, read: 1_000),
            candidate(3),
        ]
        let noPartial = [
            candidate(1, progress: 0.5, read: 9_000, canRead: false), candidate(2, canRead: false),
            candidate(3),
        ]

        let resumed = ContinueTarget.pick(candidates)
        let started = ContinueTarget.pick(noPartial)

        #expect(resumed == .resume(chapterId: id(2), number: 2, progress: 0.3))
        #expect(started == .start(chapterId: id(3), number: 3))
    }

    @Test
    func pickNoneWhenUnreadable() {
        let candidates = [
            candidate(1, progress: 0.5, read: 1_000, canRead: false), candidate(2, canRead: false),
        ]

        #expect(ContinueTarget.pick(candidates) == nil)
    }

    @Test
    func pickPrefersDated() {
        let candidates = [candidate(1, progress: 0.5), candidate(2, progress: 0.5, read: 1)]

        let target = ContinueTarget.pick(candidates)

        #expect(target == .resume(chapterId: id(2), number: 2, progress: 0.5))
    }

    @Test
    func resolveSlugs() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source("moe.test.connected", in: db)
            let series = try Seed.series(in: db)
            let connected = try Seed.origin("a", series: series, source: source, in: db)
            let disconnected = try Seed.origin(
                "b", series: series, source: nil, priority: 1, in: db)
            try Seed.chapter(1, origin: disconnected, path: "1", in: db)
            let next = try Seed.chapter(2, origin: connected, in: db)
            var slugs: [String?] = []

            let targets = try ContinueTarget.resolve(
                for: [series.id!.rawValue],
                canRead: { slug in
                    slugs.append(slug)
                    return slug != nil
                },
                in: db)

            #expect(targets[series.id!.rawValue] == .start(chapterId: next.id!, number: 2))
            #expect(slugs.count == 2)
            #expect(slugs.contains(nil))
            #expect(slugs.contains("moe.test.connected"))
        }
    }
}
