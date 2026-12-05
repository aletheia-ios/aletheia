//
//  ReadHistoryViewModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 9/10/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@MainActor
@Suite("ReadHistoryViewModel")
struct ReadHistoryViewModelTests {

    private nonisolated static let now =
        Calendar.current.date(
            from: DateComponents(year: 2026, month: 10, day: 9, hour: 21)) ?? .now

    private nonisolated static func at(daysAgo: Int, hour: Int) -> Date {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
    }

    private nonisolated static func session(
        _ series: SeriesRecord.ID, start: Date, minutes: Double, pages: Int, in db: Database
    ) throws {
        var session = ReadingSessionRecord(
            seriesId: series, seriesTitle: "Alpha", pagesRead: pages, chaptersRead: 0,
            startedDate: start, endedDate: start.addingTimeInterval(minutes * 60))
        try session.insert(db)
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
    func snapshot() async throws {
        let client = try DatabaseClient(inMemory: ())
        let id = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db).id!
            let today = Self.at(daysAgo: 0, hour: 20)
            let yesterday = Self.at(daysAgo: 1, hour: 20)
            try Self.session(series, start: today, minutes: 20, pages: 90, in: db)
            try Self.session(series, start: yesterday, minutes: 10, pages: 30, in: db)
            try Self.completed(series, chapter: 5, at: today.addingTimeInterval(300), in: db)
            try Self.completed(series, chapter: 6, at: today.addingTimeInterval(900), in: db)
            try Self.completed(series, chapter: 4, at: Self.at(daysAgo: 3, hour: 12), in: db)
            try Self.session(
                SeriesRecord.ID(rawValue: 999), start: today, minutes: 60, pages: 10, in: db)
            return series
        }

        let snapshot = try await client.reader.read { db in
            try ReadHistoryViewModel.snapshot(for: id, asOf: Self.now, in: db)
        }

        #expect(snapshot.days.count == 2)
        #expect(snapshot.days[0].id > snapshot.days[1].id)
        #expect(snapshot.days[0].sessions.map(\.finished) == [[5, 6]])
        #expect(snapshot.days[1].sessions.map(\.finished) == [[]])
        #expect(snapshot.summary.seconds == 1_800)
        #expect(snapshot.summary.sessions == 2)
        #expect(snapshot.summary.chapters == 3)
        #expect(snapshot.summary.pages == 120)
        #expect(snapshot.summary.daysRead == 2)
        #expect(snapshot.summary.streak == 2)
        #expect(snapshot.summary.longest?.seconds == 1_200)
        #expect(snapshot.summary.since == Self.at(daysAgo: 1, hour: 20))
        #expect(
            snapshot.heat == [
                Self.at(daysAgo: 0, hour: 20).addingTimeInterval(1_200).localDayKey: 90,
                Self.at(daysAgo: 1, hour: 20).addingTimeInterval(600).localDayKey: 30,
            ])
    }

    @Test
    func snapshotFollowsMerges() async throws {
        let client = try DatabaseClient(inMemory: ())
        let id = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db).id!
            let absorbed = SeriesRecord.ID(rawValue: 999)
            try Self.session(
                series, start: Self.at(daysAgo: 0, hour: 20), minutes: 20, pages: 90, in: db)
            try Self.session(
                absorbed, start: Self.at(daysAgo: 1, hour: 20), minutes: 10, pages: 30, in: db)
            try Self.completed(
                absorbed, chapter: 1, at: Self.at(daysAgo: 1, hour: 20).addingTimeInterval(300),
                in: db)
            var merged = SeriesEventRecord(
                kind: .merged, seriesId: series, seriesTitle: "Alpha", status: .reading,
                relatedId: absorbed)
            try merged.insert(db)
            return series
        }

        let snapshot = try await client.reader.read { db in
            try ReadHistoryViewModel.snapshot(for: id, asOf: Self.now, in: db)
        }

        #expect(snapshot.summary.sessions == 2)
        #expect(snapshot.summary.seconds == 1_800)
        #expect(snapshot.summary.chapters == 1)
        #expect(snapshot.days.count == 2)
    }

    @Test
    func snapshotEmpty() async throws {
        let client = try DatabaseClient(inMemory: ())
        let id = try await client.writer.write { db in try Seed.series(title: "Alpha", in: db).id! }

        let snapshot = try await client.reader.read { db in
            try ReadHistoryViewModel.snapshot(for: id, asOf: Self.now, in: db)
        }

        #expect(snapshot.days.isEmpty)
        #expect(snapshot.summary == ReadHistoryViewModel.Summary())
        #expect(snapshot.rhythm.count == ReadHistoryViewModel.window)
        #expect(snapshot.rhythm.allSatisfy { $0.seconds == 0 })
    }

    @Test
    func rhythm() {
        let sessions = [
            ReadHistoryViewModel.Session(
                id: 1, startedDate: Self.at(daysAgo: 0, hour: 9), seconds: 600, pages: 0,
                finished: []),
            ReadHistoryViewModel.Session(
                id: 2, startedDate: Self.at(daysAgo: 0, hour: 20), seconds: 300, pages: 0,
                finished: []),
            ReadHistoryViewModel.Session(
                id: 3, startedDate: Self.at(daysAgo: 7, hour: 20), seconds: 120, pages: 0,
                finished: []),
            ReadHistoryViewModel.Session(
                id: 4, startedDate: Self.at(daysAgo: 40, hour: 20), seconds: 999, pages: 0,
                finished: []),
        ]

        let rhythm = ReadHistoryViewModel.rhythm(sessions, days: 10, asOf: Self.now)

        #expect(rhythm.count == 10)
        #expect(rhythm.last?.seconds == 900)
        #expect(rhythm[2].seconds == 120)
        #expect(rhythm.map(\.seconds).reduce(0, +) == 1_020)
        #expect(rhythm.first.map { $0.date < rhythm[1].date } == true)
    }

    @Test(arguments: [
        (22, 68, 2_200, 22, ReadHistoryViewModel.Outlook.estimate(seconds: 4_600, left: 46)),
        (0, 68, 300, 0, .needsChapter(left: 68)),
        (22, 22, 2_200, 22, .caughtUp),
        (30, 22, 2_200, 22, .caughtUp),
        (5, 0, 500, 5, .unknown),
    ])
    func outlook(
        read: Int, total: Int, seconds: Int, chapters: Int, expected: ReadHistoryViewModel.Outlook
    ) {
        let outlook = ReadHistoryViewModel.outlook(
            read: read, total: total, seconds: seconds, chapters: chapters)

        #expect(outlook == expected)
    }
}
