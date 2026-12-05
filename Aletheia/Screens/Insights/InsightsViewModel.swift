//
//  InsightsViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import CoreGraphics
import Foundation
import GRDB
import Kingfisher
import Observation
import Tagged
import UIKit

@MainActor
@Observable
final class InsightsViewModel {
    struct Habit: Equatable, Sendable {
        enum Window: Hashable, Sendable {
            case morning
            case afternoon
            case evening
            case night
        }

        let window: Window
        let share: Double
        let hours: [Int]
    }

    struct Busiest: Equatable, Sendable {
        let chapters: Int
        let date: Date
        let usual: Int
    }

    struct Gap: Equatable, Sendable {
        let start: Date
        let end: Date
    }

    struct Neighbour: Identifiable, Equatable, Sendable {
        let id: Int64
        let place: Int
        let title: String
        let cover: URL?
        var added: Date?
        var seconds: Int?
        var blurred = false
        var sourceId: Int64? = nil
    }

    struct Snapshot: Equatable, Sendable {
        var position: Int?
        var librarySize = 0
        var added: [Neighbour] = []
        var rank: Int?
        var beats: Int?
        var read: [Neighbour] = []
        var seconds = 0
        var sessions = 0
        var habit: Habit?
        var busiest: Busiest?
        var gap: Gap?
        var chapters = 0
        var readingDays = 0

        var isUnlocked: Bool {
            chapters >= Gate.unlockChapters && readingDays >= Gate.unlockDays
        }

        var facts: [Fact] {
            var facts: [Fact] = []
            if let rank { facts.append(.rank(rank)) }
            if let busiest { facts.append(.busiest(busiest.chapters)) }
            if let habit { facts.append(.habit(habit.window, share: habit.share)) }
            if let gap { facts.append(.gap(gap)) }
            if let position { facts.append(.position(position)) }
            return facts
        }
    }

    enum Fact: Equatable, Sendable {
        case rank(Int)
        case busiest(Int)
        case habit(Habit.Window, share: Double)
        case gap(Gap)
        case position(Int)

        var kind: Int {
            switch self {
            case .rank: 0
            case .busiest: 1
            case .habit: 2
            case .gap: 3
            case .position: 4
            }
        }
    }

    enum Gate {
        static let rankSeries = 5
        static let beatsSeries = 10
        static let busiestChapters = 3
        static let busiestDays = 2
        static let gapDays = 14
        static let reach = 3
        static let unlockChapters = 10
        static let unlockDays = 2
    }

    private let database: DatabaseClient
    private let assets: Compositor.Assets
    private let seriesId: SeriesRecord.ID

    private(set) var snapshot: Snapshot?
    private(set) var swatches: [CoverPalette.Swatch] = []
    private(set) var failure: Failure?

    init(database: DatabaseClient, assets: Compositor.Assets, seriesId: SeriesRecord.ID) {
        self.database = database
        self.assets = assets
        self.seriesId = seriesId
    }

    func load() async {
        #if DEBUG
            if DemoMode.holds("insights") { return }
        #endif

        do {
            snapshot = try await database.reader.read { [seriesId, assets] db in
                #if DEBUG
                    try DemoMode.fault("insights")
                #endif

                return try Self.snapshot(for: seriesId, in: db, assets: assets)
            }
            failure = nil
        } catch {
            failure = Failure(error, fallback: "Couldn't Load Insights")
            AppLog.shared.log("insights load failed - \(error)", level: .error, category: .details)
        }
    }

    static func snapshot(
        for id: SeriesRecord.ID, database: DatabaseClient, assets: Compositor.Assets
    ) async -> Snapshot? {
        do {
            return try await database.reader.read { db in
                try snapshot(for: id, in: db, assets: assets)
            }
        } catch {
            AppLog.shared.log("insights tile load failed - \(error)", category: .details)
            return nil
        }
    }

    func palette(cover: URL?, modifier: AnyModifier) async {
        guard let cover else { return }

        let source: Kingfisher.Source =
            cover.isFileURL
            ? .provider(LocalFileImageDataProvider(fileURL: cover))
            : .network(KF.ImageResource(downloadURL: cover))

        do {
            let result = try await KingfisherManager.shared.retrieveImage(
                with: source, options: [.requestModifier(modifier)])
            guard let image = result.image.cgImage else { return }
            swatches = await Self.swatches(from: image)
        } catch {
            AppLog.shared.log("insights cover palette failed - \(error)", category: .details)
        }
    }

    @concurrent
    private static func swatches(from image: CGImage) async -> [CoverPalette.Swatch] {
        CoverPalette.swatches(from: image)
    }

    nonisolated static func snapshot(
        for id: SeriesRecord.ID, in db: Database, assets: Compositor.Assets
    ) throws -> Snapshot {
        var snapshot = Snapshot()
        let library = SeriesRecord.filter(SeriesRecord.Columns.inLibrary == true)
        snapshot.librarySize = try library.fetchCount(db)

        let blurred = try VisibilityGate.resolve(in: db).insights
        func neighbour(_ entry: EntryView, place: Int) -> Neighbour {
            Neighbour(
                id: entry.seriesId, place: place, title: entry.title,
                cover: assets.local(for: entry.path) ?? entry.cover,
                blurred: entry.seriesId != id.rawValue && blurred.contains(entry.seriesId),
                sourceId: entry.sourceId)
        }

        if let series = try SeriesRecord.fetchOne(db, key: id.rawValue), series.inLibrary,
            series.addedDate.known != nil
        {
            let position =
                try library
                .filter(
                    SeriesRecord.Columns.addedDate < series.addedDate
                        || (SeriesRecord.Columns.addedDate == series.addedDate
                            && Column("id") <= id.rawValue)
                )
                .fetchCount(db)
            snapshot.position = position

            let entries = EntryView.filter(EntryView.Columns.inLibrary == true)
            if let mine = try entries.filter(EntryView.Columns.seriesId == id.rawValue).fetchOne(db)
            {
                let added = EntryView.Columns.addedDate
                let seriesId = EntryView.Columns.seriesId
                let earlier =
                    try entries
                    .filter(
                        added < mine.addedDate
                            || (added == mine.addedDate && seriesId < id.rawValue)
                    )
                    .order(added.desc, seriesId.desc)
                    .limit(Gate.reach)
                    .fetchAll(db)
                let later =
                    try entries
                    .filter(
                        added > mine.addedDate
                            || (added == mine.addedDate && seriesId > id.rawValue)
                    )
                    .order(added.asc, seriesId.asc)
                    .limit(Gate.reach)
                    .fetchAll(db)

                snapshot.added = (earlier.reversed() + [mine] + later).enumerated().map {
                    offset, entry in
                    var row = neighbour(entry, place: position - earlier.count + offset)
                    row.added = entry.addedDate
                    return row
                }
            }
        }

        let absorbed = try SeriesEventRecord.absorbed(in: db)
        let seconds = try Row.fetchAll(
            db,
            sql: """
                SELECT rs.\(ReadingSessionRecord.Columns.seriesId.name) AS id,
                    s.id IS NOT NULL AS live,
                    SUM(strftime('%s', rs.\(ReadingSessionRecord.Columns.endedDate.name))
                        - strftime('%s', rs.\(ReadingSessionRecord.Columns.startedDate.name))) AS seconds
                FROM \(ReadingSessionRecord.databaseTableName) rs
                LEFT JOIN \(SeriesRecord.databaseTableName) s ON s.id = rs.\(ReadingSessionRecord.Columns.seriesId.name)
                GROUP BY rs.\(ReadingSessionRecord.Columns.seriesId.name)
                """
        ).reduce(into: [Int64: Int]()) { out, row in
            let raw: Int64 = row["id"]
            let owner = row["live"] ? raw : absorbed[SeriesRecord.ID(rawValue: raw)]?.rawValue
            guard let owner else { return }
            out[owner, default: 0] += row["seconds"] as Int? ?? 0
        }
        (snapshot.rank, snapshot.beats) = rank(of: id.rawValue, in: seconds)

        if snapshot.rank != nil {
            let window = around(id.rawValue, in: seconds)
            let entries = try EntryView.filter(
                window.map(\.id).contains(EntryView.Columns.seriesId)
            ).fetchAll(db)
            let byId = Dictionary(
                entries.map { ($0.seriesId, $0) }, uniquingKeysWith: { first, _ in first })
            snapshot.read = window.compactMap { item in
                byId[item.id].map {
                    var row = neighbour($0, place: item.place)
                    row.seconds = item.seconds
                    return row
                }
            }
        }

        let lineage = try SeriesEventRecord.lineage(of: id, in: db)
        let sessions =
            try ReadingSessionRecord
            .filter(lineage.contains(ReadingSessionRecord.Columns.seriesId))
            .fetchAll(db)
        let durations = sessions.map {
            ($0.startedDate, max(0, Int($0.endedDate.timeIntervalSince($0.startedDate))))
        }
        snapshot.seconds = durations.reduce(0) { $0 + $1.1 }
        snapshot.sessions = sessions.count
        snapshot.habit = habit(durations)

        let completed = ReadingEventRecord.Kind.chapterCompleted.rawValue
        let days = try Row.fetchAll(
            db,
            sql: """
                SELECT \(ReadingEventRecord.Columns.localDayKey.name) AS day, COUNT(*) AS count,
                    MIN(\(ReadingEventRecord.Columns.occurredDate.name)) AS first
                FROM \(ReadingEventRecord.databaseTableName)
                WHERE \(ReadingEventRecord.Columns.seriesId.name) IN (\(lineage.map { _ in "?" }.joined(separator: ", ")))
                  AND \(ReadingEventRecord.Columns.kind.name) = ?
                GROUP BY \(ReadingEventRecord.Columns.localDayKey.name)
                """,
            arguments: StatementArguments(lineage.map(\.rawValue)) + [completed])
        let usual = try Int.fetchAll(
            db,
            sql: """
                SELECT COUNT(*) FROM \(ReadingEventRecord.databaseTableName)
                WHERE \(ReadingEventRecord.Columns.kind.name) = ?
                GROUP BY \(ReadingEventRecord.Columns.localDayKey.name)
                """,
            arguments: [completed])
        snapshot.busiest = busiest(days: days.map { ($0["count"], $0["first"]) }, library: usual)

        let keys = Set(sessions.map(\.localDayKey)).union(days.map { $0["day"] as Int })
        snapshot.gap = gap(days: keys)
        snapshot.chapters = days.reduce(0) { $0 + ($1["count"] as Int) }
        snapshot.readingDays = keys.count

        return snapshot
    }

    nonisolated static func rank(of id: Int64, in seconds: [Int64: Int]) -> (
        rank: Int?, beats: Int?
    ) {
        let read = seconds.filter { $0.value > 0 }
        guard read.count >= Gate.rankSeries, let mine = read[id] else { return (nil, nil) }

        let rank = read.values.filter { $0 > mine }.count + 1
        guard read.count >= Gate.beatsSeries else { return (rank, nil) }

        let below = read.values.filter { $0 < mine }.count
        return (rank, Int((Double(below) / Double(read.count - 1) * 100).rounded(.down)))
    }

    nonisolated static func around(
        _ id: Int64, in seconds: [Int64: Int]
    ) -> [(id: Int64, place: Int, seconds: Int)] {
        let read = seconds.filter { $0.value > 0 }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
        guard let index = read.firstIndex(where: { $0.key == id }) else { return [] }

        let window = read[max(0, index - Gate.reach)...min(read.count - 1, index + Gate.reach)]
        return window.map { item in
            (item.key, read.prefix { $0.value > item.value }.count + 1, item.value)
        }
    }

    nonisolated static func habit(
        _ sessions: [(start: Date, seconds: Int)], calendar: Calendar = .current
    ) -> Habit? {
        let hours = hours(sessions, calendar: calendar)
        let total = hours.reduce(0, +)
        guard total > 0 else { return nil }

        var buckets: [Habit.Window: Int] = [:]
        for (hour, seconds) in hours.enumerated() {
            buckets[window(for: hour), default: 0] += seconds
        }
        guard let top = buckets.max(by: { $0.value < $1.value }) else { return nil }

        return Habit(window: top.key, share: Double(top.value) / Double(total), hours: hours)
    }

    nonisolated static func hours(
        _ sessions: [(start: Date, seconds: Int)], calendar: Calendar = .current
    ) -> [Int] {
        var hours = Array(repeating: 0, count: 24)
        for session in sessions {
            var cursor = session.start
            let end = session.start.addingTimeInterval(TimeInterval(session.seconds))
            while cursor < end {
                let boundary = calendar.dateInterval(of: .hour, for: cursor)?.end ?? end
                let next = min(boundary, end)
                guard next > cursor else { break }
                hours[calendar.component(.hour, from: cursor)] += Int(
                    next.timeIntervalSince(cursor))
                cursor = next
            }
        }
        return hours
    }

    nonisolated static func window(for hour: Int) -> Habit.Window {
        switch hour {
        case 5..<12: .morning
        case 12..<17: .afternoon
        case 17..<21: .evening
        default: .night
        }
    }

    nonisolated static func busiest(days: [(count: Int, date: Date)], library: [Int]) -> Busiest? {
        guard days.count >= Gate.busiestDays,
            let top = days.max(by: { $0.count < $1.count }),
            top.count >= Gate.busiestChapters
        else { return nil }

        let sorted = library.sorted()
        return Busiest(
            chapters: top.count, date: top.date,
            usual: sorted.isEmpty ? 0 : sorted[sorted.count / 2])
    }

    nonisolated static func gap(days: Set<Int>, calendar: Calendar = .current) -> Gap? {
        let dates = days.compactMap(ReadingStreak.date(from:)).sorted()
        var best: Gap?

        for (start, end) in zip(dates, dates.dropFirst()) {
            let span = calendar.dateComponents([.day], from: start, to: end).day ?? 0
            guard span >= Gate.gapDays else { continue }
            if let current = best,
                current.end.timeIntervalSince(current.start) >= end.timeIntervalSince(start)
            {
                continue
            }
            best = Gap(start: start, end: end)
        }
        return best
    }
}
