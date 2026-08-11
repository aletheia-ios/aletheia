//
//  SeriesTrackerRecord+Sync.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation
import GRDB
import Tagged

extension SeriesTrackerRecord {
    static func watermark(for seriesId: SeriesRecord.ID, in db: Database) throws -> Int {
        let highest = try Double.fetchOne(db, sql: """
            SELECT MAX(c.\(ChapterRecord.Columns.number.name))
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(OriginRecord.databaseTableName) o
              ON o.\(OriginRecord.Columns.id.name) = c.\(ChapterRecord.Columns.originId.name)
            WHERE o.\(OriginRecord.Columns.seriesId.name) = ?
              AND c.\(ChapterRecord.Columns.progress.name) >= 1
            """, arguments: [seriesId.rawValue]) ?? 0

        return max(0, Int(highest.rounded(.down)))
    }

    static func enqueue(for seriesId: SeriesRecord.ID, status: Status? = nil, in db: Database) throws {
        let links = try SeriesTrackerRecord
            .filter(Columns.seriesId == seriesId.rawValue)
            .fetchAll(db)

        guard !links.isEmpty else { return }

        let progress = try watermark(for: seriesId, in: db)

        for var link in links where !link.isInert {
            let pending = max(progress, link.pendingProgress ?? 0)
            let advances = pending > link.remoteProgress && pending != link.pendingProgress
            let finished = link.remoteStatus == .completed
            let moves = !finished && (status.map { $0 != link.remoteStatus && $0 != link.pendingStatus } ?? false)

            guard advances || moves else { continue }

            if advances { link.pendingProgress = pending }
            if moves { link.pendingStatus = status }

            AppLog.shared.log(
                "[\(link.tracker.rawValue)] enqueued \(link.remoteTitle) - progress \(advances ? String(pending) : "-"), status \(moves ? (status?.rawValue ?? "-") : "-")",
                category: "trackers.timing"
            )

            try link.update(db)
        }
    }

    static func dirty(for tracker: Tracker? = nil, in db: Database) throws -> [SeriesTrackerRecord] {
        var request = SeriesTrackerRecord
            .filter(Columns.pendingProgress != nil || Columns.pendingStatus != nil)

        if let tracker {
            request = request.filter(Columns.tracker == tracker.rawValue)
        }

        return try request.order(Columns.attemptedDate).fetchAll(db)
    }
}
