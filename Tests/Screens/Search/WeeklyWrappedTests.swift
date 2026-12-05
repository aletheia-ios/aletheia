//
//  WeeklyWrappedTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("WeeklyWrapped")
struct WeeklyWrappedTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private let now = Date(timeIntervalSince1970: 1_792_418_400)
    private let day: TimeInterval = 86_400

    private func card(_ tags: [String], publication: Publication = .Ongoing) -> Recommendation {
        Recommendation(
            id: 1, title: "Series", cover: nil, synopsis: nil, tags: tags, creators: [],
            type: .other,
            classification: .Unknown, publication: publication, year: nil)
    }

    private func session(_ series: Int64, chapters: Int, daysAgo: Double, hour: Int = 10)
        -> WeeklyWrapped.Session
    {
        let start = calendar.startOfDay(for: now.addingTimeInterval(-daysAgo * day))
        return WeeklyWrapped.Session(
            series: series, chapters: chapters,
            started: start.addingTimeInterval(TimeInterval(hour) * 3600))
    }

    @Test
    func emptyWeek() {
        let sessions = [session(1, chapters: 4, daysAgo: 9)]

        let wrapped = WeeklyWrapped.compute(
            sessions: sessions, reads: [], now: now, calendar: calendar)

        #expect(wrapped == nil)
    }

    @Test
    func week() throws {
        let sessions = [
            session(1, chapters: 3, daysAgo: 0),
            session(2, chapters: 2, daysAgo: 2),
            session(1, chapters: 5, daysAgo: 6),
        ]

        let wrapped = try #require(
            WeeklyWrapped.compute(sessions: sessions, reads: [], now: now, calendar: calendar))

        #expect(wrapped.week.chapters == 10)
        #expect(wrapped.week.series == 2)
        #expect(wrapped.week.days == [5, 0, 0, 0, 2, 0, 3])
    }

    @Test
    func themes() throws {
        let recent = (0..<3).map { now.addingTimeInterval(-Double($0) * day) }
        let reads = [
            WeeklyWrapped.Read(dates: recent, card: card(["Regression", "Academy"])),
            WeeklyWrapped.Read(dates: [now], card: card(["Academy"])),
            WeeklyWrapped.Read(dates: recent, card: card(["Villainess"]), blurred: true),
        ]

        let wrapped = try #require(
            WeeklyWrapped.compute(
                sessions: [session(1, chapters: 1, daysAgo: 0)], reads: reads, now: now,
                calendar: calendar))

        let top = try #require(wrapped.themes?.top)
        #expect(top.map(\.name) == ["Regression", "Villainess", "Academy"])
        #expect(top.first?.weight == 1)
        #expect(top.first { $0.name == "Villainess" }?.blurred == true)
        #expect(top.first { $0.name == "Regression" }?.blurred == false)
    }

    @Test
    func status() throws {
        let reads = [
            WeeklyWrapped.Read(dates: [now, now, now], card: card(["A"], publication: .Hiatus)),
            WeeklyWrapped.Read(dates: [now], card: card(["B"], publication: .Completed)),
        ]

        let wrapped = try #require(
            WeeklyWrapped.compute(
                sessions: [session(1, chapters: 1, daysAgo: 0)], reads: reads, now: now,
                calendar: calendar))

        #expect(wrapped.status?.ongoing == 0.75)
    }

    @Test
    func rhythm() throws {
        let sessions = [
            session(1, chapters: 4, daysAgo: 0, hour: 2),
            session(1, chapters: 4, daysAgo: 1, hour: 23),
            session(1, chapters: 2, daysAgo: 1, hour: 9),
        ]

        let wrapped = try #require(
            WeeklyWrapped.compute(sessions: sessions, reads: [], now: now, calendar: calendar))

        let rhythm = try #require(wrapped.rhythm)
        #expect(rhythm.daypart == .night)
        #expect(rhythm.share == 0.8)
        #expect(rhythm.grid[6][2] == 4)
        #expect(rhythm.grid[5][23] == 4)
        #expect(rhythm.grid[5][9] == 2)
    }

    @Test
    func rhythmNeedsSessions() throws {
        let sessions = [session(1, chapters: 4, daysAgo: 0), session(1, chapters: 2, daysAgo: 1)]

        let wrapped = try #require(
            WeeklyWrapped.compute(sessions: sessions, reads: [], now: now, calendar: calendar))

        #expect(wrapped.rhythm == nil)
    }
}
