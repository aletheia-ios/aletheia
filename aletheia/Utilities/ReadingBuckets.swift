//
//  ReadingBuckets.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation
import SwiftUI

enum ReadingMetric: String, CaseIterable, Identifiable, Sendable {
    case pages
    case chapters

    var id: Self { self }

    var label: String {
        switch self {
        case .pages: "Pages"
        case .chapters: "Chapters"
        }
    }

    var caption: String {
        switch self {
        case .pages: "Pages read per day"
        case .chapters: "Chapters finished per day"
        }
    }
}

enum ReadingBuckets {
    struct Bucket: Identifiable, Hashable, Sendable {
        let start: Date
        let pages: Int
        let chapters: Int
        let seconds: Int

        var id: Date { start }
        var isEmpty: Bool { pages == 0 && chapters == 0 && seconds == 0 }

        func value(_ metric: ReadingMetric) -> Int {
            switch metric {
            case .pages: pages
            case .chapters: chapters
            }
        }
    }

    static func hourly(
        _ sessions: [ReadingSessionEntry],
        on day: Date,
        calendar: Calendar = .current
    ) -> [Bucket] {
        guard let dayStart = calendar.dateInterval(of: .day, for: day)?.start else { return [] }

        let starts = (0..<24).compactMap { calendar.date(byAdding: .hour, value: $0, to: dayStart) }
        return distribute(
            sessions, into: starts, next: { calendar.date(byAdding: .hour, value: 1, to: $0) })
    }

    static func day(
        _ sessions: [ReadingSessionEntry],
        on day: Date,
        calendar: Calendar = .current
    ) -> Bucket? {
        guard let dayStart = calendar.dateInterval(of: .day, for: day)?.start else { return nil }
        return distribute(
            sessions, into: [dayStart], next: { calendar.date(byAdding: .day, value: 1, to: $0) }
        ).first
    }

    static func week(
        _ sessions: [ReadingSessionEntry],
        weekOf day: Date,
        calendar: Calendar = .current
    ) -> Bucket? {
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: day)?.start else {
            return nil
        }
        return distribute(
            sessions, into: [weekStart],
            next: { calendar.date(byAdding: .weekOfYear, value: 1, to: $0) }
        ).first
    }

    static func daily(
        _ sessions: [ReadingSessionEntry],
        weekOf day: Date,
        calendar: Calendar = .current
    ) -> [Bucket] {
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: day)?.start else {
            return []
        }

        let starts = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
        return distribute(
            sessions, into: starts, next: { calendar.date(byAdding: .day, value: 1, to: $0) })
    }

    static func averageActive(
        _ sessions: [ReadingSessionEntry],
        of granularity: Calendar.Component,
        metric: ReadingMetric,
        calendar: Calendar = .current
    ) -> Int? {
        var totals: [Date: Double] = [:]

        for session in sessions {
            let span = session.endedDate.timeIntervalSince(session.startedDate)
            let amount = Double(metric == .pages ? session.pagesRead : session.chaptersRead)
            guard amount > 0 else { continue }

            guard span > 0 else {
                if let start = calendar.dateInterval(of: granularity, for: session.startedDate)?
                    .start
                {
                    totals[start, default: 0] += amount
                }
                continue
            }

            var cursor = session.startedDate
            while cursor < session.endedDate {
                guard let interval = calendar.dateInterval(of: granularity, for: cursor) else {
                    break
                }
                let overlap = min(session.endedDate, interval.end).timeIntervalSince(
                    max(session.startedDate, interval.start))
                if overlap > 0 { totals[interval.start, default: 0] += amount * overlap / span }
                cursor = interval.end
            }
        }

        let active = totals.values.filter { $0 >= 0.5 }
        guard !active.isEmpty else { return nil }
        return Int((active.reduce(0, +) / Double(active.count)).rounded())
    }

    static func sittings(
        _ sessions: [ReadingSessionEntry],
        in bucket: Bucket,
        of granularity: Calendar.Component,
        calendar: Calendar = .current
    ) -> [ReadingSessionEntry] {
        guard let interval = calendar.dateInterval(of: granularity, for: bucket.start) else {
            return []
        }

        return sessions.filter { session in
            guard session.endedDate > session.startedDate else {
                return session.startedDate >= interval.start && session.startedDate < interval.end
            }
            return session.startedDate < interval.end && session.endedDate > interval.start
        }
    }

    private static func distribute(
        _ sessions: [ReadingSessionEntry],
        into starts: [Date],
        next: (Date) -> Date?
    ) -> [Bucket] {
        var pages = [Int](repeating: 0, count: starts.count)
        var chapters = [Int](repeating: 0, count: starts.count)
        var seconds = [Int](repeating: 0, count: starts.count)

        let ends = starts.map(next)

        for session in sessions {
            let span = session.endedDate.timeIntervalSince(session.startedDate)

            for (index, bucketStart) in starts.enumerated() {
                guard let bucketEnd = ends[index] else { continue }

                let from = max(session.startedDate, bucketStart)
                let to = min(session.endedDate, bucketEnd)

                guard span > 0 else {
                    if session.startedDate >= bucketStart, session.startedDate < bucketEnd {
                        pages[index] += session.pagesRead
                        chapters[index] += session.chaptersRead
                    }
                    continue
                }

                let overlap = to.timeIntervalSince(from)
                guard overlap > 0 else { continue }

                seconds[index] += Int(overlap.rounded())
                pages[index] += Int((Double(session.pagesRead) * overlap / span).rounded())
                chapters[index] += Int((Double(session.chaptersRead) * overlap / span).rounded())
            }
        }

        return starts.indices.map {
            Bucket(
                start: starts[$0], pages: pages[$0], chapters: chapters[$0], seconds: seconds[$0])
        }
    }
}

#if DEBUG
    extension ReadingBuckets {
        static func check() {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0)!

            func session(from: Date, to: Date, pages: Int) -> ReadingSessionEntry {
                ReadingSessionEntry(
                    id: 1,
                    seriesId: 1,
                    seriesTitle: "",
                    pagesRead: pages,
                    chaptersRead: 0,
                    startedDate: from,
                    endedDate: to,
                    localDayKey: to.localDayKey,
                    alive: true,
                    cover: nil,
                    path: nil
                )
            }

            let midnight = calendar.date(from: DateComponents(year: 2026, month: 8, day: 10))!
            let straddle = session(
                from: midnight.addingTimeInterval(-1_800),
                to: midnight.addingTimeInterval(1_800),
                pages: 40
            )

            let hours = hourly([straddle], on: midnight, calendar: calendar)
            assert(hours.count == 24)
            assert(
                hours[0].pages == 20,
                "hour 0 pages: \(hours[0].pages)")
            assert(hours[1...].allSatisfy { $0.pages == 0 })

            let instant = midnight.addingTimeInterval(3_600 * 9)
            let zero = hourly(
                [session(from: instant, to: instant, pages: 12)], on: midnight, calendar: calendar)
            assert(zero[9].pages == 12, "empty session should be in hour 9")
            assert(
                zero.reduce(0) { $0 + $1.pages } == 12,
                "counted twice")

            let before = hourly(
                [straddle], on: midnight.addingTimeInterval(-3_600), calendar: calendar)
            assert(sittings([straddle], in: hours[0], of: .hour, calendar: calendar).count == 1)
            assert(
                sittings([straddle], in: before[23], of: .hour, calendar: calendar).count == 1,
                "missing before midnight")
            assert(sittings([straddle], in: hours[5], of: .hour, calendar: calendar).isEmpty)

            let upTo = session(from: midnight, to: midnight.addingTimeInterval(3_600), pages: 5)
            assert(sittings([upTo], in: hours[0], of: .hour, calendar: calendar).count == 1)
            assert(sittings([upTo], in: hours[1], of: .hour, calendar: calendar).isEmpty)

            let week = daily([straddle], weekOf: midnight, calendar: calendar)
            assert(week.count == 7)
            assert(week.reduce(0) { $0 + $1.pages } <= 40)

            AppLog.shared.log("reading buckets ok", level: .debug, category: "stats")
        }
    }

    #Preview("Bucket check") {
        let _ = ReadingBuckets.check()

        return Text("buckets ok")
            .font(.headline)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.canvas)
    }
#endif
