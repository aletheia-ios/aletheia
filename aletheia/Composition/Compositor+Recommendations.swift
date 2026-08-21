//
//  Compositor+Recommendations.swift
//  aletheia
//
//  Created by Angelo Carasig on 20/8/2026.
//

import Foundation
import GRDB
import Tagged

extension Compositor {
    final class Recommendations: Sendable {
        private let database: DatabaseClient

        private static let ttl: TimeInterval = 3 * 24 * 60 * 60

        init(database: DatabaseClient) {
            self.database = database
        }

        func sweep() {
            guard !Constants.App.isPreview else { return }
            Task { [database] in
                let threshold = Date.now.addingTimeInterval(-Self.ttl)
                do {
                    let removed = try await database.writer.write { db in
                        try SeriesRecommendationRecord
                            .filter(SeriesRecommendationRecord.Columns.computedDate < threshold)
                            .deleteAll(db)
                    }
                    AppLog.shared.log(
                        "swept \(removed) stale recommendation(s)", category: "recommendations")
                } catch {
                    AppLog.shared.log(
                        "recommendation sweep FAILED - \(error)", level: .error,
                        category: "recommendations")
                }
            }
        }

        func fetch(seriesId: SeriesRecord.ID, packId: String) async -> SeriesRecommendationRecord? {
            do {
                return try await database.reader.read { db in
                    try SeriesRecommendationRecord
                        .filter(SeriesRecommendationRecord.Columns.seriesId == seriesId.rawValue)
                        .filter(SeriesRecommendationRecord.Columns.packId == packId)
                        .fetchOne(db)
                }
            } catch {
                AppLog.shared.log(
                    "series recommendation read failed - \(error)",
                    level: .error, category: "recommendations")
                return nil
            }
        }

        @discardableResult
        func save(
            seriesId: SeriesRecord.ID,
            packId: String,
            catalogId: Int64?,
            fingerprint: String,
            rail: Data
        ) async -> SeriesRecommendationRecord? {
            do {
                return try await database.writer.write { db in
                    try db.execute(
                        sql: """
                            INSERT INTO \(SeriesRecommendationRecord.databaseTableName)
                                (seriesId, packId, catalogId, fingerprint, rail, computedDate)
                            VALUES (?, ?, ?, ?, ?, ?)
                            ON CONFLICT(seriesId, packId) DO UPDATE SET
                                catalogId = excluded.catalogId,
                                fingerprint = excluded.fingerprint,
                                rail = excluded.rail,
                                computedDate = excluded.computedDate
                            """,
                        arguments: [
                            seriesId.rawValue, packId, catalogId, fingerprint, rail, Date.now,
                        ])

                    return try SeriesRecommendationRecord
                        .filter(SeriesRecommendationRecord.Columns.seriesId == seriesId.rawValue)
                        .filter(SeriesRecommendationRecord.Columns.packId == packId)
                        .fetchOne(db)
                }
            } catch {
                AppLog.shared.log(
                    "series recommendation write failed - \(error)",
                    level: .error, category: "recommendations")
                return nil
            }
        }
    }
}
