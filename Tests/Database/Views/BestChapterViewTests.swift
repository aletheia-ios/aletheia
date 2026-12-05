//
//  BestChapterViewTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("BestChapterView")
struct BestChapterViewTests {

    private func rows(for series: SeriesRecord, in db: Database) throws -> [BestChapterView] {
        try BestChapterView.filter(Column("seriesId") == series.id!.rawValue).fetchAll(db)
    }

    private func winners(for series: SeriesRecord, in db: Database) throws -> [BestChapterView] {
        try rows(for: series, in: db).filter { $0.rank == 1 && $0.isVisible }
    }

    @Test
    func languageBeatsOrigin() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let a = try Seed.origin("a", series: series, source: source, priority: 0, in: db)
            let b = try Seed.origin("b", series: series, source: source, priority: 1, in: db)
            try Seed.chapter(1, origin: a, language: .japanese, in: db)
            let english = try Seed.chapter(1, origin: b, language: .english, in: db)

            let all = try rows(for: series, in: db)

            #expect(all.count == 2)
            #expect(all.filter { $0.rank == 1 }.map(\.chapterId) == [english.id!.rawValue])
        }
    }

    @Test(arguments: [
        (disabled: true, installed: true),
        (disabled: false, installed: false),
    ])
    func unavailableSourceHidden(state: (disabled: Bool, installed: Bool)) throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(
                disabled: state.disabled, installed: state.installed, in: db)
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            try Seed.chapter(1, origin: origin, in: db)

            let all = try rows(for: series, in: db)

            #expect(all.isEmpty)
        }
    }

    @Test
    func downloadedSurvivesDisabledSource() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(disabled: true, in: db)
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            let downloaded = try Seed.chapter(1, origin: origin, path: "1", in: db)
            try Seed.chapter(2, origin: origin, in: db)

            let best = try winners(for: series, in: db)

            #expect(best.map(\.chapterId) == [downloaded.id!.rawValue])
        }
    }

    @Test
    func disconnectedKeepsDownloads() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: nil, in: db)
            let downloaded = try Seed.chapter(1, origin: origin, path: "1", in: db)
            try Seed.chapter(2, origin: origin, in: db)

            let best = try winners(for: series, in: db)

            #expect(best.map(\.chapterId) == [downloaded.id!.rawValue])
        }
    }

    @Test
    func hiddenCopyDoesNotCompete() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let dead = try Seed.source("dead", disabled: true, in: db)
            let live = try Seed.source("live", in: db)
            let series = try Seed.series(in: db)
            let a = try Seed.origin("a", series: series, source: dead, priority: 0, in: db)
            let b = try Seed.origin("b", series: series, source: live, priority: 1, in: db)
            try Seed.chapter(1, origin: a, in: db)
            let readable = try Seed.chapter(1, origin: b, in: db)

            let best = try winners(for: series, in: db)

            #expect(best.map(\.chapterId) == [readable.id!.rawValue])
        }
    }

    @Test(arguments: [
        (ChapterNumbering.all, false, [3.0, 3.1]),
        (ChapterNumbering.whole, false, [3.0]),
        (ChapterNumbering.split, false, [3.1]),
        (ChapterNumbering.whole, true, [3.0, 3.1]),
        (ChapterNumbering.split, true, [3.0, 3.1]),
    ])
    func numberingVisibility(numbering: ChapterNumbering, showAll: Bool, visible: [Double]) throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(
                configure: {
                    $0.numbering = numbering
                    $0.showAllChapters = showAll
                }, in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            try Seed.chapter(3, origin: origin, in: db)
            try Seed.chapter(3.1, origin: origin, in: db)

            let best = try winners(for: series, in: db)

            #expect(best.map(\.number).sorted() == visible)
        }
    }

    @Test
    func tieBreaksOnOriginId() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let first = try Seed.origin("a", series: series, source: source, priority: 0, in: db)
            let second = try Seed.origin("b", series: series, source: source, priority: 0, in: db)
            try Seed.chapter(1, origin: second, in: db)
            let winner = try Seed.chapter(1, origin: first, in: db)

            let best = try winners(for: series, in: db)

            #expect(best.map(\.chapterId) == [winner.id!.rawValue])
        }
    }

    @Test
    func tieBreaksOnChapterId() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            try SeriesLanguagePriorityRecord
                .filter(Column("seriesId") == series.id!.rawValue)
                .deleteAll(db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            let winner = try Seed.chapter(1, origin: origin, language: .korean, in: db)
            try Seed.chapter(1, origin: origin, language: .japanese, in: db)

            let best = try winners(for: series, in: db)

            #expect(best.map(\.chapterId) == [winner.id!.rawValue])
        }
    }
}
