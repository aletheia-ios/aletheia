//
//  ContinueTarget.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import GRDB
import Tagged

enum ContinueTarget: Hashable, Sendable {
    case resume(chapterId: ChapterRecord.ID, number: Double, progress: Double)
    case start(chapterId: ChapterRecord.ID, number: Double)

    var chapterId: ChapterRecord.ID {
        switch self {
        case .resume(let id, _, _), .start(let id, _): id
        }
    }

    var number: Double {
        switch self {
        case .resume(_, let number, _), .start(_, let number): number
        }
    }

    struct Candidate: Sendable {
        let chapterId: Int64
        let number: Double
        let progress: Double
        let lastReadDate: Date?
        let canRead: Bool
    }

    static func pick(_ candidates: [Candidate]) -> ContinueTarget? {
        let readable = candidates.filter(\.canRead)

        if let partial =
            readable
            .filter({ $0.progress > 0 && $0.progress < 1 })
            .max(by: { ($0.lastReadDate ?? .distantPast) < ($1.lastReadDate ?? .distantPast) })
        {
            return .resume(
                chapterId: ChapterRecord.ID(rawValue: partial.chapterId),
                number: partial.number,
                progress: partial.progress
            )
        }

        if let next =
            readable
            .filter({ $0.progress < 1 })
            .min(by: { $0.number < $1.number })
        {
            return .start(
                chapterId: ChapterRecord.ID(rawValue: next.chapterId), number: next.number)
        }

        return nil
    }

    private struct Row: Decodable, FetchableRecord, Sendable {
        let seriesId: Int64
        let chapterId: Int64
        let number: Double
        let progress: Double
        let lastReadDate: Date?
        let sourceSlug: String?
    }

    static func resolve(
        for seriesIds: [Int64],
        canRead: (String?) -> Bool = { _ in true },
        in db: Database
    ) throws -> [Int64: ContinueTarget] {
        try tallied(for: seriesIds, canRead: canRead, in: db).targets
    }

    struct Tally: Equatable, Sendable {
        var total = 0
        var read = 0
    }

    static func tallied(
        for seriesIds: [Int64],
        canRead: (String?) -> Bool = { _ in true },
        in db: Database
    ) throws -> (targets: [Int64: ContinueTarget], tallies: [Int64: Tally]) {
        guard !seriesIds.isEmpty else { return ([:], [:]) }

        let marks = seriesIds.map { _ in "?" }.joined(separator: ", ")
        let sql = """
            SELECT
                bc.seriesId AS seriesId,
                bc.chapterId AS chapterId,
                bc.number AS number,
                c.\(ChapterRecord.Columns.progress.name) AS progress,
                c.\(ChapterRecord.Columns.lastReadDate.name) AS lastReadDate,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug
            FROM \(BestChapterView.databaseTableName) bc
            JOIN \(ChapterRecord.databaseTableName) c ON c.id = bc.chapterId
            JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
            LEFT JOIN \(SourceRecord.databaseTableName) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)
            WHERE bc.seriesId IN (\(marks))
              AND bc.rank = 1
              AND bc.isVisible = 1
            """
        let rows = try Row.fetchAll(db, sql: sql, arguments: StatementArguments(seriesIds))

        let grouped = Dictionary(grouping: rows, by: \.seriesId)
        let targets = grouped.compactMapValues { chapters in
            pick(
                chapters.map {
                    Candidate(
                        chapterId: $0.chapterId, number: $0.number, progress: $0.progress,
                        lastReadDate: $0.lastReadDate, canRead: canRead($0.sourceSlug))
                })
        }
        let tallies = grouped.mapValues { chapters in
            Tally(total: chapters.count, read: chapters.count { $0.progress >= 1 })
        }
        return (targets, tallies)
    }
}
