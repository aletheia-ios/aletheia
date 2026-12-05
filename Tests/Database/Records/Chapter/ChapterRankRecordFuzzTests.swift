//
//  ChapterRankRecordFuzzTests.swift
//  Tests
//
//  Created by Angelo Carasig on 17/10/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("ChapterRankRecord fuzz")
struct ChapterRankRecordFuzzTests {

    private struct SplitMix: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private enum Pool {
        static let numbers: [Double] = [1, 2, 2.5, 3]
        static let languages = ["en", "ja", "ko"]
        static let scanlators = ["A", "B", "C"]
        static let priorities = [-1, 0, 1, 2]
        static let numbering = ["all", "whole", "split"]
        static let steps = 160
    }

    private struct Run {
        var rng: SplitMix
        var slug = 0

        mutating func pick<T>(_ items: [T]) -> T? {
            items.isEmpty ? nil : items[Int(rng.next() % UInt64(items.count))]
        }

        mutating func chance(_ percent: UInt64) -> Bool {
            rng.next() % 100 < percent
        }

        mutating func nextSlug() -> String {
            slug += 1
            return "s\(slug)"
        }
    }

    private func ids(_ sql: String, in db: Database) throws -> [Int64] {
        try Int64.fetchAll(db, sql: sql)
    }

    private func populate(_ run: inout Run, in db: Database) throws {
        for (index, slug) in ["one", "two", "three"].enumerated() {
            try Seed.source(slug, disabled: index == 2, in: db)
        }
        for name in Pool.scanlators {
            _ = try ScanlatorRecord.findOrCreate(ScanlatorRecord(id: nil, name: name), in: db)
        }
        for _ in 0..<3 {
            let series = try Seed.series(in: db)
            for _ in 0..<2 { try addOrigin(&run, to: series.id!.rawValue, in: db) }
        }
        for _ in 0..<24 { try addChapter(&run, in: db) }
    }

    private func addOrigin(_ run: inout Run, to series: Int64, in db: Database) throws {
        let source = run.pick(try ids("SELECT id FROM source", in: db))
        try db.execute(
            sql: """
                INSERT INTO origin (seriesId, sourceId, slug, url, priority, chaptersFetchedDate, fetchAttemptedDate)
                VALUES (?, ?, ?, '', ?, ?, ?)
                """,
            arguments: [
                series, run.chance(15) ? nil : source, run.nextSlug(), run.pick(Pool.priorities),
                Date(), Date(),
            ])
    }

    private func addChapter(_ run: inout Run, in db: Database) throws {
        guard let origin = run.pick(try ids("SELECT id FROM origin", in: db)) else { return }
        let scanlator = run.pick(try ids("SELECT id FROM scanlator", in: db))
        try db.execute(
            sql: """
                INSERT INTO chapter (originId, scanlatorId, slug, title, number, publishedDate, url, language, progress, path, addedDate)
                VALUES (?, ?, ?, '', ?, ?, '', ?, ?, ?, ?)
                """,
            arguments: [
                origin, scanlator, run.nextSlug(), run.pick(Pool.numbers), Date(),
                run.pick(Pool.languages),
                run.pick([0, 0.5, 1]), run.chance(25) ? "file" : nil, Date(),
            ])
    }

    private func step(_ run: inout Run, in db: Database) throws -> String {
        let chapters = try ids("SELECT id FROM chapter", in: db)
        let origins = try ids("SELECT id FROM origin", in: db)
        let series = try ids("SELECT id FROM series", in: db)
        let sources = try ids("SELECT id FROM source", in: db)
        let scanlators = try ids("SELECT id FROM scanlator", in: db)
        let chapter = run.pick(chapters)
        let origin = run.pick(origins)

        switch run.rng.next() % 20 {
        case 0, 1:
            try addChapter(&run, in: db)
            return "insert chapter"
        case 2:
            try db.execute(sql: "DELETE FROM chapter WHERE id = ?", arguments: [chapter])
            return "delete chapter \(chapter ?? -1)"
        case 3:
            let number = run.pick(Pool.numbers)
            try db.execute(
                sql: "UPDATE chapter SET number = ? WHERE id = ?", arguments: [number, chapter])
            return "chapter \(chapter ?? -1) number \(number ?? -1)"
        case 4:
            try db.execute(
                sql:
                    "UPDATE chapter SET path = CASE WHEN path IS NULL THEN 'file' END WHERE id = ?",
                arguments: [chapter])
            return "chapter \(chapter ?? -1) toggle download"
        case 5:
            let scanlator = run.pick(scanlators)
            try db.execute(
                sql: "UPDATE chapter SET scanlatorId = ? WHERE id = ?",
                arguments: [scanlator, chapter])
            return "chapter \(chapter ?? -1) scanlator \(scanlator ?? -1)"
        case 6:
            let language = run.pick(Pool.languages)
            try db.execute(
                sql: "UPDATE chapter SET language = ? WHERE id = ?", arguments: [language, chapter])
            return "chapter \(chapter ?? -1) language \(language ?? "")"
        case 7:
            let target = run.pick(origins)
            let number = run.pick(Pool.numbers)
            try db.execute(
                sql: "UPDATE chapter SET originId = ?, number = ? WHERE id = ?",
                arguments: [target, number, chapter])
            return "chapter \(chapter ?? -1) to origin \(target ?? -1) number \(number ?? -1)"
        case 8:
            guard let id = run.pick(series), let number = run.pick(Pool.numbers) else {
                return "skip"
            }
            try ChapterRecord.apply(
                progress: run.pick([0.5, 1]), readDate: .now, toNumbers: [number],
                in: SeriesRecord.ID(rawValue: id), monotonic: run.chance(50), db: db)
            return "apply progress to series \(id) number \(number)"
        case 9:
            let priority = run.pick(Pool.priorities)
            try db.execute(
                sql: "UPDATE origin SET priority = ? WHERE id = ?", arguments: [priority, origin])
            return "origin \(origin ?? -1) priority \(priority ?? 0)"
        case 10:
            let source = run.chance(25) ? nil : run.pick(sources)
            try db.execute(
                sql: "UPDATE origin SET sourceId = ? WHERE id = ?", arguments: [source, origin])
            return "origin \(origin ?? -1) source \(source ?? -1)"
        case 11:
            let target = run.pick(series)
            try db.execute(
                sql: "UPDATE origin SET seriesId = ? WHERE id = ?", arguments: [target, origin])
            return "origin \(origin ?? -1) to series \(target ?? -1)"
        case 12:
            if run.chance(50), let target = run.pick(series) {
                try addOrigin(&run, to: target, in: db)
                return "insert origin"
            }
            try db.execute(sql: "DELETE FROM origin WHERE id = ?", arguments: [origin])
            return "delete origin \(origin ?? -1)"
        case 13:
            let scanlator = run.pick(scanlators)
            let priority = run.pick(Pool.priorities)
            if run.chance(30) {
                try db.execute(
                    sql:
                        "DELETE FROM origin_scanlator_priority WHERE originId = ? AND scanlatorId = ?",
                    arguments: [origin, scanlator])
                return "delete scanlator priority \(origin ?? -1)/\(scanlator ?? -1)"
            }
            try db.execute(
                sql: """
                    INSERT INTO origin_scanlator_priority (originId, scanlatorId, priority) VALUES (?, ?, ?)
                    ON CONFLICT (originId, scanlatorId) DO UPDATE SET priority = excluded.priority
                    """,
                arguments: [origin, scanlator, priority])
            return "scanlator priority \(origin ?? -1)/\(scanlator ?? -1) = \(priority ?? 0)"
        case 14:
            let target = run.pick(series)
            let language = run.pick(Pool.languages)
            let priority = run.pick(Pool.priorities)
            if run.chance(30) {
                try db.execute(
                    sql: "DELETE FROM series_language_priority WHERE seriesId = ? AND language = ?",
                    arguments: [target, language])
                return "delete language priority \(target ?? -1)/\(language ?? "")"
            }
            try db.execute(
                sql: """
                    INSERT INTO series_language_priority (seriesId, language, priority) VALUES (?, ?, ?)
                    ON CONFLICT (seriesId, language) DO UPDATE SET priority = excluded.priority
                    """,
                arguments: [target, language, priority])
            return "language priority \(target ?? -1)/\(language ?? "") = \(priority ?? 0)"
        case 15:
            let source = run.pick(sources)
            try db.execute(
                sql: "UPDATE source SET disabled = 1 - disabled WHERE id = ?", arguments: [source])
            return "toggle source \(source ?? -1) disabled"
        case 16:
            let source = run.pick(sources)
            try db.execute(
                sql: "UPDATE source SET installed = 1 - installed WHERE id = ?", arguments: [source]
            )
            return "toggle source \(source ?? -1) installed"
        case 17:
            let target = run.pick(series)
            let numbering = run.pick(Pool.numbering)
            try db.execute(
                sql: "UPDATE series SET numbering = ?, showAllChapters = ? WHERE id = ?",
                arguments: [numbering, run.chance(20), target])
            return "series \(target ?? -1) numbering \(numbering ?? "")"
        case 18:
            if run.chance(70) {
                let fresh = try Seed.series(in: db)
                try addOrigin(&run, to: fresh.id!.rawValue, in: db)
                return "insert series \(fresh.id!.rawValue)"
            }
            try db.execute(sql: "DELETE FROM series WHERE id = ?", arguments: [run.pick(series)])
            return "delete series"
        default:
            if run.chance(50), let source = run.pick(sources) {
                try db.execute(sql: "DELETE FROM source WHERE id = ?", arguments: [source])
                try Seed.source("again-\(run.nextSlug())", in: db)
                return "delete source \(source)"
            }
            try db.execute(
                sql: "UPDATE chapter SET progress = ? WHERE id = ?",
                arguments: [run.pick([0, 0.3, 1]), chapter])
            return "chapter \(chapter ?? -1) progress"
        }
    }

    private struct Outcome {
        var failure: String?
        var checked = 0
    }

    private func fuzz(seed: Int, dropping trigger: String? = nil) throws -> Outcome {
        let client = try DatabaseClient(inMemory: ())
        var run = Run(rng: SplitMix(state: UInt64(seed)))
        try client.writer.write { db in
            try populate(&run, in: db)
            if let trigger { try db.execute(sql: "DROP TRIGGER \(trigger)") }
        }
        var history: [String] = []
        var outcome = Outcome()

        for _ in 0..<Pool.steps {
            let (described, mismatches, rows) = try client.writer.write { db in
                (
                    try step(&run, in: db), try BestChapterOracle.mismatches(in: db),
                    try BestChapterOracle.rowCount(in: db)
                )
            }
            history.append(described)
            outcome.checked += rows
            if !mismatches.isEmpty {
                outcome.failure = "seed \(seed) after \(history.suffix(3)): \(mismatches)"
                return outcome
            }
        }
        return outcome
    }

    @Test(arguments: Array(1...32))
    func randomWrites(seed: Int) throws {
        let outcome = try fuzz(seed: seed)

        #expect(outcome.failure == nil, "\(outcome.failure ?? "")")
        #expect(
            outcome.checked > Pool.steps,
            "seed \(seed) ranked almost nothing, so it tested almost nothing")
    }

    @Test(arguments: ChapterRankRecord.triggerNames.sorted())
    func catchesMissingTrigger(trigger: String) throws {
        var caught = false

        for seed in 1...32 where !caught {
            caught = try fuzz(seed: seed, dropping: trigger).failure != nil
        }

        #expect(caught, "nothing noticed \(trigger) was gone")
    }
}
