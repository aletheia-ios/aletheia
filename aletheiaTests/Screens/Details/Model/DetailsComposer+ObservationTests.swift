//
//  DetailsComposer+ObservationTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Foundation
import GRDB
import Tagged
import Testing
@testable import aletheia

@MainActor
@Suite("DetailsComposer+Observation")
struct DetailsComposerObservationTests {

    @Test
    func resetUnavailable() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.origin(series: series, source: try Seed.source(in: db), in: db)
            return series
        }
        let stored = try await client.reader.read { db in
            try Seed.stored(series.id!, registry: Seed.registry(client), in: db)
        }
        let composer = Seed.composer(.library(series.id!), in: client)
        composer.seriesId = series.id
        composer.sources.apply(stored)

        await composer.resetSeries()

        let kept = try await client.reader.read { db in
            try SeriesRecord.fetchOne(db, key: series.id!.rawValue)
        }
        #expect(composer.failure == nil)
        #expect(composer.actionFailure?.title == "Source Unavailable")
        #expect(kept != nil)
    }

    private nonisolated static func arrived(_ chapter: ChapterRecord, daysAgo: Double, in db: Database) throws {
        _ = try ChapterRecord
            .filter(key: chapter.id!.rawValue)
            .updateAll(db, ChapterRecord.Columns.addedDate.set(to: Date.now.addingTimeInterval(-daysAgo * 86_400)))
    }

    @Test
    func history() async throws {
        let client = try DatabaseClient(inMemory: ())
        let id = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let origin = try Seed.origin(series: series, source: try Seed.source(in: db), in: db)
            try Self.arrived(try Seed.chapter(1, origin: origin, in: db), daysAgo: 10, in: db)
            try Self.arrived(try Seed.chapter(2, origin: origin, in: db), daysAgo: 0, in: db)
            try Self.arrived(try Seed.chapter(3, origin: origin, in: db), daysAgo: 0, in: db)
            for (number, created) in [(1.0, 100.0), (2.0, 300.0)] {
                var panel = PanelBookmarkRecord(
                    seriesId: series.id!, seriesTitle: "Alpha", chapterNumber: number, chapterTitle: "",
                    index: 0, path: "", createdDate: Date(timeIntervalSince1970: created))
                try panel.insert(db)
            }
            for minutes in [10.0, 5.0] {
                var session = ReadingSessionRecord(
                    seriesId: series.id!, seriesTitle: "Alpha", pagesRead: 20, chaptersRead: 1,
                    startedDate: Date(timeIntervalSince1970: 1_000),
                    endedDate: Date(timeIntervalSince1970: 1_000 + minutes * 60))
                try session.insert(db)
            }
            return series.id!
        }

        let history = try await client.reader.read { db in try DetailsComposer.history(for: id, in: db) }

        #expect(history.panels == 2)
        #expect(history.panelChapter == 2)
        #expect(history.panelDate == Date(timeIntervalSince1970: 300))
        #expect(history.sessions == 2)
        #expect(history.seconds == 900)
        #expect(history.arrivals == 2)
        #expect(history.arrivalDate.map { Calendar.current.isDateInToday($0) } == true)
    }

    @Test
    func historyMirrored() async throws {
        let client = try DatabaseClient(inMemory: ())
        let id = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let first = try Seed.origin("first", series: series, source: try Seed.source("first", in: db), in: db)
            let second = try Seed.origin(
                "second", series: series, source: try Seed.source("second", in: db), priority: 1, in: db)
            for number in [1.0, 2.0] {
                try Self.arrived(try Seed.chapter(number, origin: first, in: db), daysAgo: 10, in: db)
                try Self.arrived(try Seed.chapter(number, origin: second, in: db), daysAgo: 0, in: db)
            }
            try Self.arrived(try Seed.chapter(3, origin: second, in: db), daysAgo: 0, in: db)
            return series.id!
        }

        let history = try await client.reader.read { db in try DetailsComposer.history(for: id, in: db) }

        #expect(history.arrivals == 1)
        #expect(history.arrivalDate.map { Calendar.current.isDateInToday($0) } == true)
    }

    @Test
    func historyEmpty() async throws {
        let client = try DatabaseClient(inMemory: ())
        let id = try await client.writer.write { db in try Seed.series(title: "Alpha", in: db).id! }

        let history = try await client.reader.read { db in try DetailsComposer.history(for: id, in: db) }

        #expect(history.panels == 0)
        #expect(history.panelChapter == nil)
        #expect(history.sessions == 0)
        #expect(history.seconds == 0)
        #expect(history.arrivals == 0)
        #expect(history.arrivalDate == nil)
    }
}
