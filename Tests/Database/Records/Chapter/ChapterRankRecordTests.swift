//
//  ChapterRankRecordTests.swift
//  Tests
//
//  Created by Angelo Carasig on 17/10/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("ChapterRankRecord")
struct ChapterRankRecordTests {

    private struct Fixture {
        let live: SourceRecord
        let other: SourceRecord
        let series: SeriesRecord
        let a: OriginRecord
        let b: OriginRecord
    }

    private func fixture(_ db: Database) throws -> Fixture {
        let live = try Seed.source("live", in: db)
        let other = try Seed.source("other", in: db)
        let series = try Seed.series(in: db)
        let a = try Seed.origin("a", series: series, source: live, priority: 0, in: db)
        let b = try Seed.origin("b", series: series, source: other, priority: 1, in: db)
        return Fixture(live: live, other: other, series: series, a: a, b: b)
    }

    private func winner(_ series: SeriesRecord, _ number: Double, in db: Database) throws -> Int64?
    {
        try Int64.fetchOne(
            db,
            sql:
                "SELECT chapterId FROM best_chapter WHERE seriesId = ? AND number = ? AND rank = 1",
            arguments: [series.id!.rawValue, number])
    }

    private func ranked(_ series: SeriesRecord, in db: Database) throws -> Int {
        try Int.fetchOne(
            db, sql: "SELECT COUNT(*) FROM chapter_rank WHERE seriesId = ?",
            arguments: [series.id!.rawValue]) ?? 0
    }

    private func scanlator(_ name: String, in db: Database) throws -> Int64 {
        try ScanlatorRecord.findOrCreate(ScanlatorRecord(id: nil, name: name), in: db).id!.rawValue
    }

    private func copy(
        _ number: Double, origin: OriginRecord, scanlator name: String, in db: Database
    ) throws -> ChapterRecord {
        var chapter = ChapterRecord(
            id: nil, originId: origin.id!,
            scanlatorId: ScanlatorRecord.ID(rawValue: try scanlator(name, in: db)),
            slug: "\(origin.slug)-\(name)-\(number)", title: "", number: number,
            publishedDate: .now,
            language: .english, progress: 0, lastReadDate: nil, url: Seed.url, path: nil)
        try chapter.insert(db)
        return chapter
    }

    private func expectOracle(_ db: Database, sourceLocation: SourceLocation = #_sourceLocation)
        throws
    {
        let mismatches = try BestChapterOracle.mismatches(in: db)
        #expect(mismatches.isEmpty, "\(mismatches)", sourceLocation: sourceLocation)
    }

    @Test
    func triggersInstalled() throws {
        let client = try DatabaseClient(inMemory: ())

        let present = try client.reader.read { db in
            try Set(
                String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'trigger'"))
        }

        #expect(ChapterRankRecord.triggerNames.isSubset(of: present))
        #expect(ChapterRankRecord.triggerNames.count == 12)
    }

    @Test
    func missingTrigger() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            #expect(try ChapterRankRecord.missingTriggers(in: db).isEmpty)

            try db.execute(sql: "DROP TRIGGER chapter_rank_source_au")

            #expect(try ChapterRankRecord.missingTriggers(in: db) == ["chapter_rank_source_au"])
        }
    }

    @Test
    func decodes() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let chapter = try Seed.chapter(2.5, origin: f.b, language: .japanese, in: db)

            let record = try #require(try ChapterRankRecord.fetchOne(db))

            #expect(record.id == chapter.id)
            #expect(record.seriesId == f.series.id)
            #expect(record.originId == f.b.id)
            #expect(record.number == 2.5)
            #expect(record.originPriority == 1)
            #expect(record.scanlatorPriority == 999)
            #expect(record.languagePriority == 1)
            #expect(record.rank == 1)
        }
    }

    @Test
    func refill() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            try Seed.chapter(1, origin: f.a, in: db)
            try Seed.chapter(1, origin: f.b, in: db)
            try Seed.chapter(2, origin: f.b, in: db)
            try db.execute(sql: "DELETE FROM chapter_rank")

            try ChapterRankRecord.refill(db: db)

            #expect(try ranked(f.series, in: db) == 3)
            try expectOracle(db)
        }
    }

    @Test
    func betterCopyArrives() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let worse = try Seed.chapter(1, origin: f.b, in: db)
            #expect(try winner(f.series, 1, in: db) == worse.id!.rawValue)

            let better = try Seed.chapter(1, origin: f.a, in: db)

            #expect(try winner(f.series, 1, in: db) == better.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func worseCopyArrives() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let better = try Seed.chapter(1, origin: f.a, in: db)

            try Seed.chapter(1, origin: f.b, in: db)

            #expect(try winner(f.series, 1, in: db) == better.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func unreadableCopyArrives() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let dead = try Seed.source("dead", disabled: true, in: db)
            let deadOrigin = try Seed.origin(
                "dead", series: f.series, source: dead, priority: -1, in: db)
            let live = try Seed.chapter(1, origin: f.b, in: db)

            try Seed.chapter(1, origin: deadOrigin, in: db)

            #expect(try ranked(f.series, in: db) == 1)
            #expect(try winner(f.series, 1, in: db) == live.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func downloadedCopyArrives() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let dead = try Seed.source("dead", disabled: true, in: db)
            let deadOrigin = try Seed.origin(
                "dead", series: f.series, source: dead, priority: -1, in: db)
            try Seed.chapter(1, origin: f.b, in: db)

            let downloaded = try Seed.chapter(1, origin: deadOrigin, path: "file", in: db)

            #expect(try winner(f.series, 1, in: db) == downloaded.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func winnerDeleted() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let better = try Seed.chapter(1, origin: f.a, in: db)
            let worse = try Seed.chapter(1, origin: f.b, in: db)

            _ = try ChapterRecord.deleteOne(db, key: better.id!.rawValue)

            #expect(try winner(f.series, 1, in: db) == worse.id!.rawValue)
            try expectOracle(db)

            _ = try ChapterRecord.deleteOne(db, key: worse.id!.rawValue)
            #expect(try ranked(f.series, in: db) == 0)
            try expectOracle(db)
        }
    }

    @Test
    func numberChanges() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let moving = try Seed.chapter(1, origin: f.a, in: db)
            let staying = try Seed.chapter(1, origin: f.b, in: db)
            try Seed.chapter(2, origin: f.b, in: db)

            try db.execute(
                sql: "UPDATE chapter SET number = 2 WHERE id = ?", arguments: [moving.id!.rawValue])

            #expect(try winner(f.series, 1, in: db) == staying.id!.rawValue)
            #expect(try winner(f.series, 2, in: db) == moving.id!.rawValue)
            #expect(try ranked(f.series, in: db) == 3)
            try expectOracle(db)
        }
    }

    @Test
    func pathChanges() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let dead = try Seed.source("dead", disabled: true, in: db)
            let deadOrigin = try Seed.origin(
                "dead", series: f.series, source: dead, priority: -1, in: db)
            let offline = try Seed.chapter(1, origin: deadOrigin, in: db)
            let live = try Seed.chapter(1, origin: f.b, in: db)

            try db.execute(
                sql: "UPDATE chapter SET path = 'file' WHERE id = ?",
                arguments: [offline.id!.rawValue])

            #expect(try winner(f.series, 1, in: db) == offline.id!.rawValue)
            try expectOracle(db)

            try db.execute(
                sql: "UPDATE chapter SET path = NULL WHERE id = ?",
                arguments: [offline.id!.rawValue])
            #expect(try winner(f.series, 1, in: db) == live.id!.rawValue)
            #expect(try ranked(f.series, in: db) == 1)
            try expectOracle(db)
        }
    }

    @Test
    func scanlatorChanges() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let first = try copy(1, origin: f.a, scanlator: "First", in: db)
            let second = try copy(1, origin: f.a, scanlator: "Second", in: db)
            let preferred = try scanlator("Preferred", in: db)
            var priority = OriginScanlatorPriorityRecord(
                originId: f.a.id!, scanlatorId: ScanlatorRecord.ID(rawValue: preferred),
                priority: -1)
            try priority.insert(db)
            #expect(try winner(f.series, 1, in: db) == first.id!.rawValue)

            try db.execute(
                sql: "UPDATE chapter SET scanlatorId = ? WHERE id = ?",
                arguments: [preferred, second.id!.rawValue])

            #expect(try winner(f.series, 1, in: db) == second.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func languageChanges() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let first = try Seed.chapter(1, origin: f.a, language: .english, in: db)
            let second = try Seed.chapter(1, origin: f.b, language: .english, in: db)
            try db.execute(sql: "DELETE FROM series_language_priority WHERE language = 'ko'")

            try db.execute(
                sql: "UPDATE chapter SET language = 'ko' WHERE id = ?",
                arguments: [first.id!.rawValue])

            #expect(try winner(f.series, 1, in: db) == second.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func chapterMovesOrigin() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let elsewhere = try Seed.series(in: db)
            let target = try Seed.origin(
                "x", series: elsewhere, source: f.live, priority: 0, in: db)
            let moving = try Seed.chapter(1, origin: f.a, in: db)
            let staying = try Seed.chapter(1, origin: f.b, in: db)

            try db.execute(
                sql: "UPDATE chapter SET originId = ? WHERE id = ?",
                arguments: [target.id!.rawValue, moving.id!.rawValue])

            #expect(try winner(f.series, 1, in: db) == staying.id!.rawValue)
            #expect(try winner(elsewhere, 1, in: db) == moving.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func unchangedUpdateSkipped() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let chapter = try Seed.chapter(1, origin: f.a, in: db)
            try Seed.chapter(1, origin: f.b, in: db)
            let before = db.totalChangesCount

            try db.execute(
                sql: "UPDATE chapter SET number = number WHERE id = ?",
                arguments: [chapter.id!.rawValue])

            #expect(db.totalChangesCount - before == 1)
        }
    }

    @Test
    func progressSkipsRank() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            try Seed.chapter(1, origin: f.a, in: db)
            try Seed.chapter(1, origin: f.b, in: db)
            let before = db.totalChangesCount

            try ChapterRecord.apply(
                progress: 1, readDate: .now, toNumbers: [1], in: f.series.id!, db: db)

            #expect(db.totalChangesCount - before == 2)
            #expect(
                try Double.fetchOne(db, sql: "SELECT progress FROM best_chapter WHERE rank = 1")
                    == 1)
            try expectOracle(db)
        }
    }

    @Test
    func originPrioritySwaps() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            try Seed.chapter(1, origin: f.a, in: db)
            let onB = try Seed.chapter(1, origin: f.b, in: db)

            try db.execute(
                sql: "UPDATE origin SET priority = 1 - priority WHERE seriesId = ?",
                arguments: [f.series.id!.rawValue])

            #expect(try winner(f.series, 1, in: db) == onB.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test(arguments: [true, false])
    func originSourceChanges(disconnect: Bool) throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let dead = try Seed.source("dead", disabled: true, in: db)
            try Seed.chapter(1, origin: f.a, in: db)
            let downloaded = try Seed.chapter(2, origin: f.a, path: "file", in: db)
            let onB = try Seed.chapter(1, origin: f.b, in: db)

            try db.execute(
                sql: "UPDATE origin SET sourceId = ? WHERE id = ?",
                arguments: [disconnect ? nil : dead.id!.rawValue, f.a.id!.rawValue])

            #expect(try winner(f.series, 1, in: db) == onB.id!.rawValue)
            #expect(try winner(f.series, 2, in: db) == downloaded.id!.rawValue)
            #expect(try ranked(f.series, in: db) == 2)
            try expectOracle(db)
        }
    }

    @Test
    func originMovesSeries() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let target = try Seed.series(in: db)
            let resident = try Seed.origin("t", series: target, source: f.live, priority: 0, in: db)
            let moving = try Seed.chapter(1, origin: f.a, in: db)
            let staying = try Seed.chapter(1, origin: f.b, in: db)
            let theirs = try Seed.chapter(1, origin: resident, in: db)

            try db.execute(
                sql: "UPDATE origin SET seriesId = ?, priority = 5 WHERE id = ?",
                arguments: [target.id!.rawValue, f.a.id!.rawValue])

            #expect(try winner(f.series, 1, in: db) == staying.id!.rawValue)
            #expect(try winner(target, 1, in: db) == theirs.id!.rawValue)
            #expect(try ranked(target, in: db) == 2)
            #expect(
                try Int64.fetchOne(
                    db, sql: "SELECT seriesId FROM chapter_rank WHERE chapterId = ?",
                    arguments: [moving.id!.rawValue]) == target.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func originDeleted() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            try Seed.chapter(1, origin: f.a, in: db)
            try Seed.chapter(2, origin: f.a, in: db)
            let onB = try Seed.chapter(1, origin: f.b, in: db)

            _ = try OriginRecord.deleteOne(db, key: f.a.id!.rawValue)

            #expect(try winner(f.series, 1, in: db) == onB.id!.rawValue)
            #expect(try ranked(f.series, in: db) == 1)
            try expectOracle(db)
        }
    }

    @Test
    func seriesDeleted() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            try Seed.chapter(1, origin: f.a, in: db)
            try Seed.chapter(1, origin: f.b, in: db)

            _ = try SeriesRecord.deleteOne(db, key: f.series.id!.rawValue)

            #expect(try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM chapter_rank") == 0)
            try expectOracle(db)
        }
    }

    @Test(arguments: ["disabled", "installed"])
    func sourceToggles(column: String) throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let onA = try Seed.chapter(1, origin: f.a, in: db)
            let onB = try Seed.chapter(1, origin: f.b, in: db)
            let off = column == "disabled" ? 1 : 0

            try db.execute(
                sql: "UPDATE source SET \(column) = ? WHERE id = ?",
                arguments: [off, f.live.id!.rawValue])

            #expect(try winner(f.series, 1, in: db) == onB.id!.rawValue)
            try expectOracle(db)

            try db.execute(
                sql: "UPDATE source SET \(column) = ? WHERE id = ?",
                arguments: [1 - off, f.live.id!.rawValue])
            #expect(try winner(f.series, 1, in: db) == onA.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func sourceDeleted() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            try Seed.chapter(1, origin: f.a, in: db)
            let downloaded = try Seed.chapter(2, origin: f.a, path: "file", in: db)
            let onB = try Seed.chapter(1, origin: f.b, in: db)

            _ = try SourceRecord.deleteOne(db, key: f.live.id!.rawValue)

            #expect(try winner(f.series, 1, in: db) == onB.id!.rawValue)
            #expect(try winner(f.series, 2, in: db) == downloaded.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func scanlatorPriorities() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let first = try copy(1, origin: f.a, scanlator: "First", in: db)
            let second = try copy(1, origin: f.a, scanlator: "Second", in: db)
            let firstId = try scanlator("First", in: db)
            let secondId = try scanlator("Second", in: db)

            try db.execute(
                sql:
                    "INSERT INTO origin_scanlator_priority (originId, scanlatorId, priority) VALUES (?, ?, 0), (?, ?, 1)",
                arguments: [f.a.id!.rawValue, secondId, f.a.id!.rawValue, firstId])

            #expect(try winner(f.series, 1, in: db) == second.id!.rawValue)
            try expectOracle(db)

            try db.execute(sql: "UPDATE origin_scanlator_priority SET priority = 1 - priority")
            #expect(try winner(f.series, 1, in: db) == first.id!.rawValue)
            try expectOracle(db)

            try db.execute(
                sql: "DELETE FROM origin_scanlator_priority WHERE scanlatorId = ?",
                arguments: [firstId])
            #expect(try winner(f.series, 1, in: db) == second.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func languagePriorities() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            let english = try Seed.chapter(1, origin: f.b, language: .english, in: db)
            let japanese = try Seed.chapter(1, origin: f.a, language: .japanese, in: db)
            #expect(try winner(f.series, 1, in: db) == english.id!.rawValue)

            try db.execute(
                sql:
                    "UPDATE series_language_priority SET priority = -1 WHERE seriesId = ? AND language = 'ja'",
                arguments: [f.series.id!.rawValue])

            #expect(try winner(f.series, 1, in: db) == japanese.id!.rawValue)
            try expectOracle(db)

            try db.execute(
                sql: "DELETE FROM series_language_priority WHERE seriesId = ?",
                arguments: [f.series.id!.rawValue])
            #expect(try winner(f.series, 1, in: db) == japanese.id!.rawValue)
            try expectOracle(db)

            try db.execute(
                sql:
                    "INSERT INTO series_language_priority (seriesId, language, priority) VALUES (?, 'en', 0)",
                arguments: [f.series.id!.rawValue])
            #expect(try winner(f.series, 1, in: db) == english.id!.rawValue)
            try expectOracle(db)
        }
    }

    @Test
    func numberingChanges() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            try Seed.chapter(3, origin: f.a, in: db)
            try Seed.chapter(3.5, origin: f.a, in: db)
            let before = db.totalChangesCount

            try db.execute(
                sql: "UPDATE series SET numbering = 'split' WHERE id = ?",
                arguments: [f.series.id!.rawValue])

            #expect(db.totalChangesCount - before == 1)
            try expectOracle(db)
            try db.execute(
                sql: "UPDATE series SET showAllChapters = 1 WHERE id = ?",
                arguments: [f.series.id!.rawValue])
            try expectOracle(db)
        }
    }

    @Test
    func observationFollowsRank() async throws {
        let client = try DatabaseClient(inMemory: ())
        let live = try await client.writer.write { db in
            let f = try fixture(db)
            try Seed.chapter(1, origin: f.a, progress: 1, in: db)
            try Seed.chapter(1, origin: f.b, in: db)
            return f.live
        }
        let observation = ValueObservation.tracking { db in
            try Int.fetchOne(db, sql: "SELECT unreadCount FROM entry_view") ?? -1
        }

        var counts: [Int] = []
        for try await count in observation.values(in: client.reader) {
            counts.append(count)
            if counts.count == 1 {
                try await client.writer.write { db in
                    try db.execute(
                        sql: "UPDATE source SET disabled = 1 WHERE id = ?",
                        arguments: [live.id!.rawValue])
                }
            } else {
                break
            }
        }

        #expect(counts == [0, 1])
    }

    @Test
    func wipe() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let f = try fixture(db)
            try Seed.chapter(1, origin: f.a, in: db)
            try Seed.chapter(1, origin: f.b, in: db)

            for record in DatabaseClient.allRecords.reversed() {
                _ = try record.deleteAll(db)
            }

            #expect(try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM chapter_rank") == 0)
        }
    }
}
