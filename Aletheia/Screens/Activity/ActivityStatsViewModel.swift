//
//  ActivityStatsViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

@MainActor
@Observable
final class StatsViewModel {
    private let database: DatabaseClient

    private(set) var snapshot: Snapshot?
    private(set) var failure: Failure?

    @ObservationIgnored private(set) var stream: Task<Void, Never>?

    private enum Rule {
        static let heatWeeks = 16
        static let chartDays = 16 * 7
        static let chartLimit = 500
    }

    init(database: DatabaseClient) {
        self.database = database
    }

    deinit {
        stream?.cancel()
    }

    func observe(asOf: Date = .now) {
        guard stream == nil else { return }
        let heatKey =
            Calendar.current.date(
                byAdding: .weekOfYear, value: -(Rule.heatWeeks - 1), to: asOf
            )?.localDayKey ?? 0

        stream = Task { [weak self, database] in
            let observation =
                ValueObservation
                .tracking { db in
                    #if DEBUG
                        try DemoMode.fault("activity-stats")
                    #endif

                    return try Self.stored(asOf: asOf, heatKey: heatKey, in: db)
                }
                .removeDuplicates()

            do {
                for try await stored in observation.values(in: database.reader) {
                    guard let self, !Task.isCancelled else { break }
                    self.snapshot = stored
                    self.failure = nil
                }
            } catch {
                guard let self else { return }
                self.failure = Failure(error, fallback: "Couldn't Load Reading Activity")
                AppLog.shared.log(
                    "stats observation failed - \(error)", level: .error, category: .app)
            }
        }
    }

    func retry() {
        stream?.cancel()
        stream = nil
        failure = nil
        observe()
    }

    // MARK: Query

    nonisolated private static func stored(
        asOf: Date,
        heatKey: Int,
        in db: Database
    ) throws -> Snapshot {
        let resolved = try VisibilityGate.resolve(in: db)
        let hidden = resolved.activity.filter { $0.value == .hidden }.map(\.key)
        let blurred = Set(resolved.activity.filter { $0.value == .blurred }.keys)

        let excluding = StatementArguments(hidden)
        func visible(_ column: String) -> String {
            hidden.isEmpty
                ? "1"
                : "\(column) NOT IN (\(hidden.map { _ in "?" }.joined(separator: ", ")))"
        }

        let chapters =
            try Int.fetchOne(
                db,
                sql: """
                    SELECT COUNT(*)
                    FROM \(ReadingEventRecord.databaseTableName)
                    WHERE \(ReadingEventRecord.Columns.kind.name) = ?
                      AND \(visible(ReadingEventRecord.Columns.seriesId.name))
                    """,
                arguments: [ReadingEventRecord.Kind.chapterCompleted.rawValue] + excluding
            ) ?? 0

        let (seconds, pages) =
            try Row.fetchOne(
                db,
                sql: """
                    SELECT
                        IFNULL(SUM(
                            strftime('%s', \(ReadingSessionRecord.Columns.endedDate.name))
                            - strftime('%s', \(ReadingSessionRecord.Columns.startedDate.name))
                        ), 0) AS seconds,
                        IFNULL(SUM(\(ReadingSessionRecord.Columns.pagesRead.name)), 0) AS pages
                    FROM \(ReadingSessionRecord.databaseTableName)
                    WHERE \(visible(ReadingSessionRecord.Columns.seriesId.name))
                    """,
                arguments: excluding
            ).map { ($0["seconds"] as Int? ?? 0, $0["pages"] as Int? ?? 0) } ?? (0, 0)

        let days = try Int.fetchAll(
            db,
            sql: """
                SELECT DISTINCT \(ReadingEventRecord.Columns.localDayKey.name)
                FROM \(ReadingEventRecord.databaseTableName)
                WHERE \(visible(ReadingEventRecord.Columns.seriesId.name))
                UNION
                SELECT DISTINCT \(ReadingSessionRecord.Columns.localDayKey.name)
                FROM \(ReadingSessionRecord.databaseTableName)
                WHERE \(visible(ReadingSessionRecord.Columns.seriesId.name))
                """,
            arguments: excluding + excluding
        )
        let daySet = Set(days)

        let heatRows = try Row.fetchAll(
            db,
            sql: """
                SELECT
                    \(ReadingSessionRecord.Columns.localDayKey.name) AS day,
                    IFNULL(SUM(\(ReadingSessionRecord.Columns.pagesRead.name)), 0) AS pages,
                    IFNULL(SUM(\(ReadingSessionRecord.Columns.chaptersRead.name)), 0) AS chapters
                FROM \(ReadingSessionRecord.databaseTableName)
                WHERE \(ReadingSessionRecord.Columns.localDayKey.name) >= ?
                  AND \(visible(ReadingSessionRecord.Columns.seriesId.name))
                GROUP BY day
                """,
            arguments: [heatKey] + excluding
        )
        let heat = Dictionary(
            uniqueKeysWithValues: heatRows.map {
                ($0["day"] as Int? ?? 0, $0["pages"] as Int? ?? 0)
            }
        )
        let heatChapters = Dictionary(
            uniqueKeysWithValues: heatRows.map {
                ($0["day"] as Int? ?? 0, $0["chapters"] as Int? ?? 0)
            }
        )

        let chartKey =
            Calendar.current.date(
                byAdding: .day, value: -(Rule.chartDays - 1), to: asOf
            )?.localDayKey ?? 0

        let recent = try ReadingSessionEntry.fetch(
            sinceKey: chartKey,
            excluded: Set(hidden),
            limit: Rule.chartLimit,
            in: db
        )
        let details = try details(for: recent, in: db)

        return Snapshot(
            chaptersAllTime: chapters,
            secondsAllTime: seconds,
            pagesAllTime: pages,
            currentRun: ReadingStreak.current(days: daySet, asOf: asOf),
            longestRun: ReadingStreak.longest(days: daySet),
            heat: heat,
            heatChapters: heatChapters,
            heatStartKey: heatKey,
            recent: recent,
            details: details,
            blurred: blurred
        )
    }

    nonisolated private static func details(
        for sessions: [ReadingSessionEntry], in db: Database
    ) throws -> [Int64: SessionDetail] {
        guard !sessions.isEmpty else { return [:] }

        let seriesIds = Array(Set(sessions.map(\.seriesId)))
        let series = try Row.fetchAll(
            db,
            RichfulEntryView
                .select(
                    RichfulEntryView.Columns.seriesId,
                    RichfulEntryView.Columns.authors,
                    RichfulEntryView.Columns.totalChapterCount,
                    RichfulEntryView.Columns.readChapterCount,
                    RichfulEntryView.Columns.lastReadChapterNumber
                )
                .filter(seriesIds.contains(RichfulEntryView.Columns.seriesId))
        )
        .reduce(into: [Int64: (authors: String?, total: Int, read: Int, last: Double?)]()) {
            out, row in
            let authors: String? = row[RichfulEntryView.Columns.authors]
            out[row[RichfulEntryView.Columns.seriesId]] = (
                authors?.isEmpty == true ? nil : authors,
                row[RichfulEntryView.Columns.totalChapterCount],
                row[RichfulEntryView.Columns.readChapterCount] ?? 0,
                row[RichfulEntryView.Columns.lastReadChapterNumber]
            )
        }

        let marks = sessions.map { _ in "?" }.joined(separator: ", ")
        let finished = try Row.fetchAll(
            db,
            sql: """
                SELECT rs.id AS sessionId, ev.\(ReadingEventRecord.Columns.chapterNumber.name) AS number
                FROM \(ReadingSessionRecord.databaseTableName) rs
                JOIN \(ReadingEventRecord.databaseTableName) ev
                  ON ev.\(ReadingEventRecord.Columns.seriesId.name) = rs.\(ReadingSessionRecord.Columns.seriesId.name)
                 AND ev.\(ReadingEventRecord.Columns.occurredDate.name)
                     BETWEEN rs.\(ReadingSessionRecord.Columns.startedDate.name)
                         AND rs.\(ReadingSessionRecord.Columns.endedDate.name)
                WHERE rs.id IN (\(marks))
                  AND ev.\(ReadingEventRecord.Columns.kind.name) = ?
                """,
            arguments: StatementArguments(sessions.map(\.id))
                + [ReadingEventRecord.Kind.chapterCompleted.rawValue]
        )
        .reduce(into: [Int64: [Double]]()) { out, row in
            out[row["sessionId"], default: []].append(row["number"])
        }

        let partial = sessions.filter { finished[$0.id] == nil }
        let reading: [Int64: SessionDetail.Reading] =
            partial.isEmpty
            ? [:]
            : try Row.fetchAll(
                db,
                sql: """
                    SELECT rs.id AS sessionId,
                           c.\(ChapterRecord.Columns.number.name) AS number,
                           MAX(c.\(ChapterRecord.Columns.progress.name)) AS progress,
                           MAX(c.\(ChapterRecord.Columns.lastReadDate.name)) AS readDate
                    FROM \(ReadingSessionRecord.databaseTableName) rs
                    JOIN \(OriginRecord.databaseTableName) o
                      ON o.\(OriginRecord.Columns.seriesId.name) = rs.\(ReadingSessionRecord.Columns.seriesId.name)
                    JOIN \(ChapterRecord.databaseTableName) c
                      ON c.\(ChapterRecord.Columns.originId.name) = o.id
                     AND c.\(ChapterRecord.Columns.lastReadDate.name)
                         BETWEEN rs.\(ReadingSessionRecord.Columns.startedDate.name)
                             AND rs.\(ReadingSessionRecord.Columns.endedDate.name)
                    WHERE rs.id IN (\(partial.map { _ in "?" }.joined(separator: ", ")))
                    GROUP BY rs.id, c.\(ChapterRecord.Columns.number.name)
                    """,
                arguments: StatementArguments(partial.map(\.id))
            )
            .reduce(into: [Int64: (SessionDetail.Reading, Date)]()) { out, row in
                let date: Date = row["readDate"]
                let id: Int64 = row["sessionId"]
                guard out[id].map({ $0.1 < date }) ?? true else { return }
                out[id] = (
                    SessionDetail.Reading(number: row["number"], progress: row["progress"]), date
                )
            }
            .mapValues(\.0)

        let numbers = sessions.reduce(into: [Int64: Double]()) { out, session in
            out[session.id] = finished[session.id]?.max() ?? reading[session.id]?.number
        }
        let placed = Array(Set(sessions.filter { numbers[$0.id] != nil }.map(\.seriesId)))
        let placedNumbers = Array(Set(numbers.values))
        let best: [Int64: [Double: (id: Int64, progress: Double)]] =
            placed.isEmpty
            ? [:]
            : try Row.fetchAll(
                db,
                sql: """
                    SELECT bc.seriesId AS seriesId, bc.number AS number,
                           bc.chapterId AS chapterId, bc.progress AS progress
                    FROM \(BestChapterView.databaseTableName) bc
                    WHERE bc.seriesId IN (\(placed.map { _ in "?" }.joined(separator: ", ")))
                      AND bc.number IN (\(placedNumbers.map { _ in "?" }.joined(separator: ", ")))
                      AND bc.rank = 1
                      AND bc.isVisible = 1
                    """,
                arguments: StatementArguments(placed) + StatementArguments(placedNumbers)
            )
            .reduce(into: [Int64: [Double: (id: Int64, progress: Double)]]()) { out, row in
                out[row["seriesId"], default: [:]][row["number"]] = (
                    row["chapterId"], row["progress"]
                )
            }

        return sessions.reduce(into: [Int64: SessionDetail]()) { out, session in
            let info = series[session.seriesId]
            let chapter = numbers[session.id].flatMap { number in
                best[session.seriesId]?[number].map { row -> ContinueTarget in
                    let id = ChapterRecord.ID(rawValue: row.id)
                    return row.progress > 0 && row.progress < 1
                        ? .resume(chapterId: id, number: number, progress: row.progress)
                        : .start(chapterId: id, number: number)
                }
            }
            out[session.id] = SessionDetail(
                authors: info?.authors,
                totalChapters: info?.total ?? 0,
                finished: (finished[session.id] ?? []).sorted(),
                reading: reading[session.id],
                readChapters: info?.read ?? 0,
                lastRead: info?.last,
                chapter: chapter)
        }
    }
}

// MARK: - Snapshot

extension StatsViewModel {
    struct Snapshot: Equatable, Sendable {
        let chaptersAllTime: Int
        let secondsAllTime: Int
        let pagesAllTime: Int
        let currentRun: Int
        let longestRun: Int
        let heat: [Int: Int]
        let heatChapters: [Int: Int]
        let heatStartKey: Int

        func heat(for metric: ReadingMetric) -> [Int: Int] {
            switch metric {
            case .pages: heat
            case .chapters: heatChapters
            }
        }
        let recent: [ReadingSessionEntry]
        var details: [Int64: SessionDetail] = [:]
        var blurred: Set<Int64> = []

        var isEmpty: Bool {
            chaptersAllTime == 0 && secondsAllTime == 0 && recent.isEmpty
        }
    }

    struct SessionDetail: Equatable, Sendable {
        let authors: String?
        let totalChapters: Int
        let finished: [Double]
        var reading: Reading? = nil
        var readChapters = 0
        var lastRead: Double? = nil
        var chapter: ContinueTarget? = nil

        struct Reading: Equatable, Sendable {
            let number: Double
            let progress: Double
        }
    }
}
