//
//  ReadHistoryViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

@MainActor
@Observable
final class ReadHistoryViewModel {
    struct Session: Identifiable, Equatable, Sendable {
        let id: Int64
        let startedDate: Date
        let seconds: Int
        let pages: Int
        let finished: [Double]
    }

    struct Day: Identifiable, Equatable, Sendable {
        let id: Int
        let sessions: [Session]

        var seconds: Int { sessions.reduce(0) { $0 + $1.seconds } }
    }

    struct Bucket: Identifiable, Equatable, Sendable {
        let date: Date
        let seconds: Int

        var id: Date { date }
    }

    struct Summary: Equatable, Sendable {
        var seconds = 0
        var sessions = 0
        var chapters = 0
        var pages = 0
        var daysRead = 0
        var streak = 0
        var since: Date?
        var last: Date?
        var longest: Session?
    }

    struct Snapshot: Equatable, Sendable {
        let days: [Day]
        let rhythm: [Bucket]
        let heat: [Int: Int]
        let summary: Summary
    }

    enum Outlook: Equatable {
        case estimate(seconds: Int, left: Int)
        case needsChapter(left: Int)
        case caughtUp
        case unknown
    }

    nonisolated static let window = 35

    private let database: DatabaseClient
    private let seriesId: SeriesRecord.ID

    let readCount: Int
    let totalCount: Int

    private(set) var days: [Day] = []
    private(set) var rhythm: [Bucket] = []
    private(set) var heat: [Int: Int] = [:]
    private(set) var summary = Summary()
    private(set) var isLoading = false
    private(set) var failure: Failure?

    @ObservationIgnored private var stream: Task<Void, Never>?

    init(database: DatabaseClient, seriesId: SeriesRecord.ID, readCount: Int, totalCount: Int) {
        self.database = database
        self.seriesId = seriesId
        self.readCount = readCount
        self.totalCount = totalCount
    }

    deinit {
        stream?.cancel()
    }

    var outlook: Outlook {
        Self.outlook(
            read: readCount, total: totalCount, seconds: summary.seconds, chapters: summary.chapters
        )
    }

    func observe() {
        guard stream == nil else { return }
        isLoading = true
        failure = nil

        #if DEBUG
            if DemoMode.holds("history") { return }
        #endif

        stream = Task { [weak self, database, seriesId] in
            let observation =
                ValueObservation
                .tracking { db in
                    #if DEBUG
                        try DemoMode.fault("history")
                    #endif

                    return try Self.snapshot(for: seriesId, asOf: .now, in: db)
                }
                .removeDuplicates()

            do {
                for try await snapshot in observation.values(in: database.reader) {
                    guard let self, !Task.isCancelled else { break }
                    self.days = snapshot.days
                    self.rhythm = snapshot.rhythm
                    self.heat = snapshot.heat
                    self.summary = snapshot.summary
                    self.isLoading = false
                    self.failure = nil
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.isLoading = false
                self.failure = Failure(error, fallback: "Couldn't Load Read History")
                self.stream = nil
                AppLog.shared.log(
                    "read history observation failed - \(error)", level: .error, category: .details)
            }
        }
    }

    func retry() {
        stream?.cancel()
        stream = nil
        observe()
    }

    nonisolated static func snapshot(
        for seriesId: SeriesRecord.ID,
        asOf now: Date,
        in db: Database
    ) throws -> Snapshot {
        let lineage = try SeriesEventRecord.lineage(of: seriesId, in: db)

        let records =
            try ReadingSessionRecord
            .filter(lineage.contains(ReadingSessionRecord.Columns.seriesId))
            .order(ReadingSessionRecord.Columns.startedDate.desc)
            .fetchAll(db)

        let events =
            try ReadingEventRecord
            .filter(lineage.contains(ReadingEventRecord.Columns.seriesId))
            .filter(
                ReadingEventRecord.Columns.kind == ReadingEventRecord.Kind.chapterCompleted.rawValue
            )
            .fetchAll(db)

        let rows = records.compactMap { record -> (day: Int, session: Session)? in
            guard let id = record.id else { return nil }

            let finished =
                events
                .filter {
                    $0.occurredDate >= record.startedDate && $0.occurredDate <= record.endedDate
                }
                .map(\.chapterNumber)

            let session = Session(
                id: id.rawValue,
                startedDate: record.startedDate,
                seconds: max(0, Int(record.endedDate.timeIntervalSince(record.startedDate))),
                pages: record.pagesRead,
                finished: Array(Set(finished)).sorted()
            )
            return (record.localDayKey, session)
        }

        let sessions = rows.map(\.session)
        let keys = Set(rows.map(\.day))

        let days = Dictionary(grouping: rows, by: \.day)
            .map { Day(id: $0.key, sessions: $0.value.map(\.session)) }
            .sorted { $0.id > $1.id }

        let summary = Summary(
            seconds: sessions.reduce(0) { $0 + $1.seconds },
            sessions: sessions.count,
            chapters: Set(events.map(\.chapterNumber)).count,
            pages: sessions.reduce(0) { $0 + $1.pages },
            daysRead: keys.count,
            streak: ReadingStreak.current(days: keys, asOf: now),
            since: sessions.last?.startedDate,
            last: sessions.first?.startedDate,
            longest: sessions.max { $0.seconds < $1.seconds }
        )

        return Snapshot(
            days: days,
            rhythm: rhythm(sessions, days: window, asOf: now),
            heat: rows.reduce(into: [:]) { $0[$1.day, default: 0] += $1.session.pages },
            summary: summary
        )
    }

    nonisolated static func rhythm(_ sessions: [Session], days: Int, asOf now: Date) -> [Bucket] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)

        var seconds: [Date: Int] = [:]
        for session in sessions {
            seconds[calendar.startOfDay(for: session.startedDate), default: 0] += session.seconds
        }

        return (0..<days).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).map {
                Bucket(date: $0, seconds: seconds[$0] ?? 0)
            }
        }
    }

    nonisolated static func outlook(read: Int, total: Int, seconds: Int, chapters: Int) -> Outlook {
        guard total > 0 else { return .unknown }
        let left = max(0, total - read)
        guard left > 0 else { return .caughtUp }
        guard chapters > 0 else { return .needsChapter(left: left) }
        return .estimate(seconds: seconds * left / chapters, left: left)
    }
}
