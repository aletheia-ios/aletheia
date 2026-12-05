//
//  WeeklyWrapped.swift
//  Aletheia
//
//  Created by Angelo Carasig on 19/10/2026.
//

import Foundation
import GRDB
import Tagged

struct WeeklyWrapped: Equatable, Sendable {
    struct Week: Equatable, Sendable {
        let chapters: Int
        let series: Int
        let days: [Int]
    }

    struct Theme: Equatable, Sendable {
        let name: String
        let weight: Double
        let blurred: Bool
    }

    struct Themes: Equatable, Sendable {
        let top: [Theme]
        let rising: Theme?
    }

    struct Status: Equatable, Sendable {
        let ongoing: Double
    }

    struct Rhythm: Equatable, Sendable {
        let daypart: Daypart
        let share: Double
        let busiest: Int?
        let grid: [[Int]]
    }

    enum Daypart: Sendable {
        case morning, afternoon, evening, night

        init(hour: Int) {
            switch hour {
            case 5..<12: self = .morning
            case 12..<17: self = .afternoon
            case 17..<22: self = .evening
            default: self = .night
            }
        }
    }

    struct Session: Sendable {
        let series: Int64
        let chapters: Int
        let started: Date
    }

    struct Read: Sendable {
        let dates: [Date]
        let card: Recommendation?
        var blurred = false
    }

    private struct Key: Equatable {
        let day: Int
        let build: String?
        let sessions: Int
        let latest: Date?
        let gate: VisibilityGate.Resolved
        let obscured: Set<Int64>
    }

    @MainActor private static var cached: (key: Key, value: WeeklyWrapped?)?

    let week: Week
    let themes: Themes?
    let status: Status?
    let rhythm: Rhythm?

    private enum Rule {
        static let days = 7
        static let window: TimeInterval = 7 * 86_400
        static let themes = 3
        static let tagDepth = 5
        static let minSessions = 3
        static let hours = 24
    }

    @MainActor
    static func load(
        database: DatabaseClient, service: RecommendationsService, privacy: Compositor.Privacy,
        now: Date = .now
    ) async -> WeeklyWrapped? {
        let since = now.addingTimeInterval(-2 * Rule.window)
        do {
            let (sessions, resolved, concealed, latest) = try await database.reader.read { db in
                let resolved = try VisibilityGate.resolve(in: db)
                let sessions =
                    try ReadingSessionRecord
                    .filter(ReadingSessionRecord.Columns.startedDate >= since)
                    .fetchAll(db)
                    .map {
                        Session(
                            series: $0.seriesId.rawValue, chapters: $0.chaptersRead,
                            started: $0.startedDate)
                    }
                let latest = [
                    try Date.fetchOne(
                        db, ChapterRecord.select(max(ChapterRecord.Columns.lastReadDate))),
                    try Date.fetchOne(
                        db, ReadingEventRecord.select(max(ReadingEventRecord.Columns.occurredDate))),
                    try Date.fetchOne(
                        db, ReadingSessionRecord.select(max(ReadingSessionRecord.Columns.endedDate))
                    ),
                ].compactMap { $0 }.max()
                return (
                    sessions, resolved, try VisibilityGate.concealed(in: db, resolved: resolved),
                    latest
                )
            }

            let key = Key(
                day: now.localDayKey, build: await service.selectedBuild, sessions: sessions.count,
                latest: latest, gate: resolved,
                obscured: concealed.series.filter { concealed.obscures($0, privacy: privacy) })
            if let cached, cached.key == key { return cached.value }

            let hidden = Set(resolved.activity.filter { $0.value == .hidden }.keys)
            let library = try await LibrarySeries.read(from: database, reads: true).filter {
                !hidden.contains($0.id)
            }
            let cards = (try? await service.matched(library)) ?? library.map { _ in nil }
            let reads = zip(library, cards).map { series, card in
                Read(
                    dates: series.reads, card: card,
                    blurred: resolved.insights.contains(series.id)
                        || resolved.activity(series.id) == .blurred
                        || concealed.obscures(series.id, privacy: privacy))
            }
            let value = compute(
                sessions: sessions.filter { !hidden.contains($0.series) }, reads: reads, now: now)
            cached = (key, value)
            return value
        } catch {
            AppLog.shared.log(
                "weekly wrapped failed - \(error)", level: .error, category: .recommendations)
            return nil
        }
    }

    static func compute(
        sessions: [Session], reads: [Read], now: Date, calendar: Calendar = .current
    )
        -> WeeklyWrapped?
    {
        let start = now.addingTimeInterval(-Rule.window)
        let before = start.addingTimeInterval(-Rule.window)

        let recent = sessions.filter { $0.started >= start && $0.started <= now }
        let chapters = recent.map(\.chapters).reduce(0, +)
        guard chapters > 0 else { return nil }

        return WeeklyWrapped(
            week: Week(
                chapters: chapters, series: Set(recent.map(\.series)).count,
                days: days(recent, now: now, calendar: calendar)),
            themes: themes(reads, from: start, before: before, to: now),
            status: status(reads, from: start, to: now),
            rhythm: rhythm(recent, now: now, calendar: calendar))
    }

    private static func days(_ sessions: [Session], now: Date, calendar: Calendar) -> [Int] {
        var days = [Int](repeating: 0, count: Rule.days)
        for session in sessions {
            guard let day = day(of: session.started, now: now, calendar: calendar) else { continue }
            days[day] += session.chapters
        }
        return days
    }

    private static func day(of date: Date, now: Date, calendar: Calendar) -> Int? {
        let back =
            calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)
            ).day ?? Rule.days
        return (0..<Rule.days).contains(back) ? Rule.days - 1 - back : nil
    }

    private static func themes(_ reads: [Read], from start: Date, before: Date, to now: Date)
        -> Themes?
    {
        var current: [String: Double] = [:]
        var kept: [String: Double] = [:]
        var then: [String: Double] = [:]
        for read in reads {
            guard let tags = read.card?.tags.prefix(Rule.tagDepth) else { continue }
            let recent = Double(read.dates.filter { $0 >= start && $0 <= now }.count)
            let earlier = Double(read.dates.filter { $0 >= before && $0 < start }.count)
            for (rank, tag) in tags.enumerated() {
                let weight = 1 / Double(rank + 1)
                current[tag, default: 0] += recent * weight
                then[tag, default: 0] += earlier * weight
                if read.blurred { kept[tag, default: 0] += recent * weight }
            }
        }
        func theme(_ name: String, weight: Double) -> Theme {
            let total = current[name] ?? 0
            return Theme(
                name: name, weight: weight, blurred: total > 0 && (kept[name] ?? 0) * 2 >= total)
        }

        let ranked = current.filter { $0.value > 0 }
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }
            .prefix(Rule.themes)
        guard let best = ranked.first?.value else { return nil }
        let top = ranked.map { theme($0.key, weight: $0.value / best) }
        let names = Set(top.map(\.name))

        let currentTotal = current.values.reduce(0, +)
        let thenTotal = then.values.reduce(0, +)
        var rising: Theme?
        if thenTotal > 0 {
            rising = current.keys
                .filter { !names.contains($0) }
                .map { ($0, (current[$0] ?? 0) / currentTotal - (then[$0] ?? 0) / thenTotal) }
                .filter { $0.1 > 0 }
                .max { ($0.1, $1.0) < ($1.1, $0.0) }
                .map { theme($0.0, weight: (current[$0.0] ?? 0) / best) }
        }
        return Themes(top: top, rising: rising)
    }

    private static func status(_ reads: [Read], from start: Date, to now: Date) -> Status? {
        var ongoing = 0.0
        var completed = 0.0
        for read in reads {
            let count = Double(read.dates.filter { $0 >= start && $0 <= now }.count)
            switch read.card?.publication {
            case .Ongoing, .Hiatus: ongoing += count
            case .Completed: completed += count
            default: continue
            }
        }
        let total = ongoing + completed
        guard total > 0 else { return nil }
        return Status(ongoing: ongoing / total)
    }

    private static func rhythm(_ sessions: [Session], now: Date, calendar: Calendar) -> Rhythm? {
        guard sessions.count >= Rule.minSessions else { return nil }
        var hours = [Int](repeating: 0, count: Rule.hours)
        var grid = [[Int]](repeating: [Int](repeating: 0, count: Rule.hours), count: Rule.days)
        var days: [Int: Int] = [:]
        for session in sessions {
            let weight = max(session.chapters, 1)
            let hour = calendar.component(.hour, from: session.started)
            hours[hour] += weight
            days[calendar.component(.weekday, from: session.started), default: 0] += weight
            if let day = day(of: session.started, now: now, calendar: calendar) {
                grid[day][hour] += weight
            }
        }
        var parts: [Daypart: Int] = [:]
        for (hour, weight) in hours.enumerated() {
            parts[Daypart(hour: hour), default: 0] += weight
        }
        let total = hours.reduce(0, +)
        guard total > 0, let top = parts.max(by: { $0.value < $1.value }) else { return nil }
        let busiest =
            days.count > 1 ? days.max(by: { ($0.value, $1.key) < ($1.value, $0.key) })?.key : nil
        return Rhythm(
            daypart: top.key, share: Double(top.value) / Double(total), busiest: busiest, grid: grid
        )
    }
}
