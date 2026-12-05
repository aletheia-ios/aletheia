//
//  DetailsComposer+ObservationTests.swift
//  Tests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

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

    private nonisolated static func day(_ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: day, hour: 12))
            ?? .now
    }

    private nonisolated static func completed(
        _ series: SeriesRecord.ID, chapter: Double, at date: Date, in db: Database
    ) throws {
        var event = ReadingEventRecord(
            kind: .chapterCompleted, seriesId: series, seriesTitle: "Alpha", chapterNumber: chapter,
            occurredDate: date)
        try event.insert(db)
    }

    @Test
    func history() async throws {
        let client = try DatabaseClient(inMemory: ())
        let id = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let origin = try Seed.origin(series: series, source: try Seed.source(in: db), in: db)
            let opened = try Seed.chapter(1, origin: origin, in: db)
            _ =
                try ChapterRecord
                .filter(key: opened.id!.rawValue)
                .updateAll(db, ChapterRecord.Columns.lastReadDate.set(to: Self.day(3)))
            for (number, created) in [(1.0, 100.0), (2.0, 300.0)] {
                var panel = PanelBookmarkRecord(
                    seriesId: series.id!, seriesTitle: "Alpha", chapterNumber: number,
                    chapterTitle: "",
                    index: 0, path: "", createdDate: Date(timeIntervalSince1970: created))
                try panel.insert(db)
            }
            for minutes in [10.0, 5.0] {
                var session = ReadingSessionRecord(
                    seriesId: series.id!, seriesTitle: "Alpha", pagesRead: 20, chaptersRead: 1,
                    startedDate: Self.day(5),
                    endedDate: Self.day(5).addingTimeInterval(minutes * 60))
                try session.insert(db)
            }
            try Self.completed(series.id!, chapter: 2, at: Self.day(5), in: db)
            return series.id!
        }

        let history = try await client.reader.read { db in
            try DetailsComposer.history(for: id, in: db)
        }

        #expect(history.panels == 2)
        #expect(history.panelChapter == 2)
        #expect(history.sessions == 2)
        #expect(history.seconds == 900)
        #expect(history.firstRead == Self.day(3))
    }

    @Test
    func historyFinished() async throws {
        let client = try DatabaseClient(inMemory: ())
        let id = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db).id!
            try Self.completed(series, chapter: 1, at: Self.day(1), in: db)
            try Self.completed(series, chapter: 2, at: Self.day(2), in: db)
            try Self.completed(series, chapter: 2, at: Self.day(2).addingTimeInterval(600), in: db)
            try Self.completed(series, chapter: 1, at: Self.day(9), in: db)
            return series
        }

        let history = try await client.reader.read { db in
            try DetailsComposer.history(for: id, in: db)
        }

        #expect(history.firstRead == Self.day(1))
        #expect(history.finished == Self.day(2))
        #expect(history.rereads == 1)
    }

    @Test
    func historyEmpty() async throws {
        let client = try DatabaseClient(inMemory: ())
        let id = try await client.writer.write { db in try Seed.series(title: "Alpha", in: db).id! }

        let history = try await client.reader.read { db in
            try DetailsComposer.history(for: id, in: db)
        }

        #expect(history.panels == 0)
        #expect(history.panelChapter == nil)
        #expect(history.sessions == 0)
        #expect(history.seconds == 0)
        #expect(history.firstRead == nil)
        #expect(history.finished == nil)
        #expect(history.rereads == 0)
    }
}
