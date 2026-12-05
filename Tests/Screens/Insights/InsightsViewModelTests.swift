//
//  InsightsViewModelTests.swift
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
@Suite("InsightsViewModel")
struct InsightsViewModelTests {

    private nonisolated static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    private nonisolated static func at(
        day: Int, hour: Int, minute: Int = 0, in calendar: Calendar = .current
    ) -> Date {
        calendar.date(
            from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))
            ?? .now
    }

    private nonisolated static func session(
        _ series: SeriesRecord.ID, start: Date, minutes: Double, in db: Database
    ) throws {
        var session = ReadingSessionRecord(
            seriesId: series, seriesTitle: "Alpha", pagesRead: 10, chaptersRead: 1,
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
    func rankGated() {
        let seconds: [Int64: Int] = [1: 100, 2: 200, 3: 300, 4: 400, 5: 0]

        let result = InsightsViewModel.rank(of: 1, in: seconds)

        #expect(result.rank == nil)
        #expect(result.beats == nil)
    }

    @Test
    func rankWithoutBeats() {
        let seconds: [Int64: Int] = [1: 100, 2: 200, 3: 300, 4: 400, 5: 500]

        let result = InsightsViewModel.rank(of: 2, in: seconds)

        #expect(result.rank == 4)
        #expect(result.beats == nil)
    }

    @Test
    func rankWithBeats() {
        let seconds = Dictionary(uniqueKeysWithValues: (1...10).map { (Int64($0), $0 * 100) })

        let result = InsightsViewModel.rank(of: 7, in: seconds)

        #expect(result.rank == 4)
        #expect(result.beats == 66)
    }

    @Test
    func aroundAtEdge() {
        let seconds = Dictionary(uniqueKeysWithValues: (1...10).map { (Int64($0), $0 * 100) })

        let window = InsightsViewModel.around(1, in: seconds)

        #expect(window.map(\.id) == [4, 3, 2, 1])
        #expect(window.map(\.place) == [7, 8, 9, 10])
    }

    @Test
    func aroundTied() {
        let seconds: [Int64: Int] = [1: 500, 2: 500, 3: 100, 4: 0]

        let window = InsightsViewModel.around(3, in: seconds)

        #expect(window.map(\.id) == [1, 2, 3])
        #expect(window.map(\.place) == [1, 1, 3])
    }

    @Test(arguments: [
        (4, InsightsViewModel.Habit.Window.night),
        (5, .morning),
        (11, .morning),
        (12, .afternoon),
        (16, .afternoon),
        (17, .evening),
        (20, .evening),
        (21, .night),
        (0, .night),
    ])
    func window(hour: Int, expected: InsightsViewModel.Habit.Window) {
        let window = InsightsViewModel.window(for: hour)

        #expect(window == expected)
    }

    @Test
    func hoursAcrossMidnight() {
        let start = Self.at(day: 1, hour: 23, minute: 30, in: Self.utc)

        let hours = InsightsViewModel.hours([(start, 3_600)], calendar: Self.utc)

        #expect(hours[23] == 1_800)
        #expect(hours[0] == 1_800)
        #expect(hours.reduce(0, +) == 3_600)
    }

    @Test
    func habitNight() throws {
        let sessions = [
            (Self.at(day: 1, hour: 23, in: Self.utc), 2_700),
            (Self.at(day: 2, hour: 1, in: Self.utc), 900),
            (Self.at(day: 3, hour: 14, in: Self.utc), 400),
        ]

        let habit = try #require(InsightsViewModel.habit(sessions, calendar: Self.utc))

        #expect(habit.window == .night)
        #expect(habit.share == 0.9)
        #expect(habit.hours.count == 24)
    }

    @Test
    func habitEmpty() {
        let habit = InsightsViewModel.habit(
            [(Self.at(day: 1, hour: 9, in: Self.utc), 0)], calendar: Self.utc)

        #expect(habit == nil)
    }

    @Test
    func busiest() {
        let big = Self.at(day: 4, hour: 20)

        let busiest = InsightsViewModel.busiest(
            days: [(5, big), (2, Self.at(day: 6, hour: 20))], library: [10, 1, 4, 3, 2])

        #expect(busiest == InsightsViewModel.Busiest(chapters: 5, date: big, usual: 3))
    }

    @Test
    func busiestGated() {
        let single = InsightsViewModel.busiest(days: [(9, Self.at(day: 4, hour: 20))], library: [9])
        let small = InsightsViewModel.busiest(
            days: [(2, Self.at(day: 4, hour: 20)), (1, Self.at(day: 5, hour: 20))], library: [2, 1])

        #expect(single == nil)
        #expect(small == nil)
    }

    @Test
    func gap() throws {
        let days = [1, 14, 34, 49].map { offset in
            Calendar.current.date(byAdding: .day, value: offset, to: Self.at(day: 1, hour: 12))
                ?? .now
        }

        let gap = try #require(InsightsViewModel.gap(days: Set(days.map(\.localDayKey))))

        #expect(Calendar.current.isDate(gap.start, inSameDayAs: days[1]))
        #expect(Calendar.current.isDate(gap.end, inSameDayAs: days[2]))
    }

    @Test
    func gapGated() {
        let days = [0, 13, 26].map { offset in
            Calendar.current.date(byAdding: .day, value: offset, to: Self.at(day: 1, hour: 12))
                ?? .now
        }

        let gap = InsightsViewModel.gap(days: Set(days.map(\.localDayKey)))

        #expect(gap == nil)
    }

    @Test
    func snapshot() async throws {
        let client = try DatabaseClient(inMemory: ())
        let ids = try await client.writer.write { db in
            try ["A", "B", "C", "D", "E"].enumerated().map { offset, title in
                let id = try Seed.series(
                    title: title, configure: { $0.addedDate = Self.at(day: offset + 1, hour: 9) },
                    in: db
                ).id!
                try Self.session(
                    id, start: Self.at(day: 10, hour: 22), minutes: Double(offset + 1) * 10, in: db)
                return id
            }
        }
        let target = ids[2]
        try await client.writer.write { db in
            for chapter in [1.0, 2.0, 3.0] {
                try Self.completed(target, chapter: chapter, at: Self.at(day: 10, hour: 22), in: db)
            }
            try Self.completed(target, chapter: 4, at: Self.at(day: 30, hour: 22), in: db)
        }
        let assets = Compositor.Assets(
            database: client, registry: Seed.registry(client), network: NetworkService())

        let snapshot = try await client.reader.read { db in
            try InsightsViewModel.snapshot(for: target, in: db, assets: assets)
        }

        #expect(snapshot.position == 3)
        #expect(snapshot.librarySize == 5)
        #expect(snapshot.added.map(\.title) == ["A", "B", "C", "D", "E"])
        #expect(snapshot.added.map(\.place) == [1, 2, 3, 4, 5])
        #expect(snapshot.rank == 3)
        #expect(snapshot.beats == nil)
        #expect(snapshot.read.map(\.title) == ["E", "D", "C", "B", "A"])
        #expect(snapshot.seconds == 1_800)
        #expect(snapshot.sessions == 1)
        #expect(snapshot.habit?.window == .night)
        #expect(snapshot.busiest?.chapters == 3)
        #expect(
            snapshot.gap.map {
                Calendar.current.isDate($0.end, inSameDayAs: Self.at(day: 30, hour: 22))
            } == true)
    }

    @Test
    func foldsMergedTime() async throws {
        let client = try DatabaseClient(inMemory: ())
        let ids = try await client.writer.write { db in
            try ["A", "B", "C", "D", "E"].enumerated().map { offset, title in
                let id = try Seed.series(title: title, in: db).id!
                try Self.session(
                    id, start: Self.at(day: 10, hour: 22), minutes: Double(offset + 1) * 10, in: db)
                return id
            }
        }
        let target = ids[0]
        try await client.writer.write { db in
            let gone = SeriesRecord.ID(rawValue: 999)
            try Self.session(gone, start: Self.at(day: 11, hour: 22), minutes: 100, in: db)
            var merged = SeriesEventRecord(
                kind: .merged, seriesId: target, seriesTitle: "A", status: .reading, relatedId: gone
            )
            try merged.insert(db)
        }
        let assets = Compositor.Assets(
            database: client, registry: Seed.registry(client), network: NetworkService())

        let snapshot = try await client.reader.read { db in
            try InsightsViewModel.snapshot(for: target, in: db, assets: assets)
        }

        #expect(snapshot.seconds == 6_600)
        #expect(snapshot.sessions == 2)
        #expect(snapshot.rank == 1)
        #expect(snapshot.read.first?.title == "A")
    }

    @Test
    func blursNeighbours() async throws {
        let client = try DatabaseClient(inMemory: ())
        let ids = try await client.writer.write { db in
            var veiled = try Seed.collection("Veiled", in: db)
            veiled.insightsVisibility = .blurred
            try veiled.update(db)
            return try ["A", "B", "C"].enumerated().map { offset, title in
                let series = try Seed.series(
                    title: title, configure: { $0.addedDate = Self.at(day: offset + 1, hour: 9) },
                    in: db)
                if title != "A" { try Seed.member(series, of: veiled, in: db) }
                return series.id!
            }
        }
        let target = ids[1]
        let assets = Compositor.Assets(
            database: client, registry: Seed.registry(client), network: NetworkService())

        let snapshot = try await client.reader.read { db in
            try InsightsViewModel.snapshot(for: target, in: db, assets: assets)
        }

        #expect(snapshot.added.map(\.title) == ["A", "B", "C"])
        #expect(snapshot.added.map(\.place) == [1, 2, 3])
        #expect(snapshot.added.map(\.blurred) == [false, false, true])
    }
}
