//
//  ReadingBucketsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("ReadingBuckets")
struct ReadingBucketsTests {

    private let hour: TimeInterval = 3_600
    private let day: TimeInterval = 86_400
    private let monday = Date(timeIntervalSince1970: 1_767_571_200)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.firstWeekday = 2
        return calendar
    }

    private func session(
        _ id: Int64 = 1, from start: TimeInterval, to end: TimeInterval, pages: Int,
        chapters: Int = 0
    ) -> ReadingSessionEntry {
        ReadingSessionEntry(
            id: id, seriesId: 1, seriesTitle: "Alpha", pagesRead: pages, chaptersRead: chapters,
            startedDate: monday.addingTimeInterval(start),
            endedDate: monday.addingTimeInterval(end),
            localDayKey: 0, alive: true, cover: nil, path: nil)
    }

    @Test
    func hourlySplit() {
        let sittings = [session(from: 13.5 * hour, to: 14.5 * hour, pages: 60, chapters: 2)]

        let buckets = ReadingBuckets.hourly(
            sittings, on: monday.addingTimeInterval(10 * hour), calendar: calendar)

        #expect(buckets.count == 24)
        #expect(buckets.first?.start == monday)
        #expect(
            buckets[13]
                == ReadingBuckets.Bucket(
                    start: monday.addingTimeInterval(13 * hour), pages: 30, chapters: 1,
                    seconds: 1_800))
        #expect(
            buckets[14]
                == ReadingBuckets.Bucket(
                    start: monday.addingTimeInterval(14 * hour), pages: 30, chapters: 1,
                    seconds: 1_800))
        #expect(
            buckets.enumerated().filter { ![13, 14].contains($0.offset) }.allSatisfy {
                $0.element.isEmpty
            })
    }

    @Test
    func hourlyInstant() {
        let sittings = [session(from: 9.25 * hour, to: 9.25 * hour, pages: 5, chapters: 1)]

        let buckets = ReadingBuckets.hourly(sittings, on: monday, calendar: calendar)

        #expect(buckets[9].pages == 5)
        #expect(buckets[9].chapters == 1)
        #expect(buckets[9].seconds == 0)
        #expect(buckets.map(\.pages).reduce(0, +) == 5)
    }

    @Test
    func dailyAcrossMidnight() {
        let sittings = [session(from: 23 * hour, to: 25 * hour, pages: 20)]

        let buckets = ReadingBuckets.daily(
            sittings, weekOf: monday.addingTimeInterval(2 * day), calendar: calendar)

        #expect(buckets.count == 7)
        #expect(buckets.first?.start == monday)
        #expect(buckets.map(\.pages) == [10, 10, 0, 0, 0, 0, 0])
        #expect(buckets[0].seconds == 3_600)
    }

    @Test
    func singleDay() throws {
        let sittings = [
            session(1, from: 23 * hour, to: 25 * hour, pages: 20),
            session(2, from: 2 * day, to: 2 * day + hour, pages: 7),
        ]

        let bucket = try #require(
            ReadingBuckets.day(
                sittings, on: monday.addingTimeInterval(day + hour), calendar: calendar))

        #expect(bucket.start == monday.addingTimeInterval(day))
        #expect(bucket.pages == 10)
    }

    @Test
    func week() throws {
        let sittings = [
            session(1, from: hour, to: 2 * hour, pages: 4, chapters: 1),
            session(2, from: 3 * day, to: 3 * day + hour, pages: 6, chapters: 1),
            session(3, from: -day, to: -day + hour, pages: 100),
        ]

        let bucket = try #require(
            ReadingBuckets.week(
                sittings, weekOf: monday.addingTimeInterval(4 * day), calendar: calendar))

        #expect(bucket.start == monday)
        #expect(bucket.value(.pages) == 10)
        #expect(bucket.value(.chapters) == 2)
        #expect(bucket.seconds == 7_200)
    }

    @Test
    func averageActive() {
        let sittings = [
            session(1, from: 10 * hour, to: 10.5 * hour, pages: 10),
            session(2, from: 12 * hour, to: 12.5 * hour, pages: 20),
        ]

        let average = ReadingBuckets.averageActive(
            sittings, of: .hour, metric: .pages, calendar: calendar)

        #expect(average == 15)
    }

    @Test
    func averageEmpty() {
        let sittings = [session(from: hour, to: 2 * hour, pages: 10, chapters: 0)]

        #expect(
            ReadingBuckets.averageActive([], of: .day, metric: .pages, calendar: calendar) == nil)
        #expect(
            ReadingBuckets.averageActive(sittings, of: .day, metric: .chapters, calendar: calendar)
                == nil)
    }

    @Test
    func sittingsHalfOpen() {
        let onTheHour = session(1, from: 14 * hour, to: 14.5 * hour, pages: 1)
        let straddler = session(2, from: 13.5 * hour, to: 14.5 * hour, pages: 1)
        let instant = session(3, from: 13.25 * hour, to: 13.25 * hour, pages: 1)
        let bucket = ReadingBuckets.Bucket(
            start: monday.addingTimeInterval(13 * hour), pages: 0, chapters: 0, seconds: 0)

        let listed = ReadingBuckets.sittings(
            [onTheHour, straddler, instant], in: bucket, of: .hour, calendar: calendar)

        #expect(listed.map(\.id) == [2, 3])
    }

    @Test
    func bucketValue() {
        let bucket = ReadingBuckets.Bucket(start: monday, pages: 12, chapters: 3, seconds: 0)

        #expect(bucket.value(.pages) == 12)
        #expect(bucket.value(.chapters) == 3)
        #expect(!bucket.isEmpty)
    }
}
