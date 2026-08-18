//
//  Compositor+Impressions.swift
//  aletheia
//
//  Created by Angelo Carasig on 15/8/2026.
//

import Foundation
import GRDB
import Tagged

extension Compositor {
    final class Impressions: Sendable {
        private let database: DatabaseClient
        private let writer: Writer

        init(database: DatabaseClient) {
            self.database = database
            self.writer = Writer(database: database)
        }

        static func batch() -> String { UUID().uuidString }

        func shown(
            _ recommendation: Recommendation,
            rank: Int,
            batchId: String,
            seed: SeriesRecord.ID,
            seedCatalogId: CatalogID?,
            modelVersion: String,
            alreadyInLibrary: Bool,
            surface: RecommendationImpressionRecord.Surface = .detailsRail
        ) {
            let record = RecommendationImpressionRecord(
                catalogId: Int64(recommendation.catalogId.rawValue),
                catalogTitle: recommendation.title,
                seedSeriesId: seed,
                seedCatalogId: seedCatalogId.map { Int64($0.rawValue) },
                batchId: batchId,
                rank: rank,
                surface: surface,
                modelVersion: modelVersion,
                score: Double(recommendation.score),
                confidence: Double(recommendation.confidence),
                blockTag: Double(recommendation.blocks.tag),
                blockEmbedding: Double(recommendation.blocks.embedding),
                blockEra: Double(recommendation.blocks.era),
                alreadyInLibrary: alreadyInLibrary)

            Task { await writer.enqueue(record) }
        }

        func tapped(catalogId: CatalogID, batchId: String) {
            Task { await writer.tapped(catalogId: Int64(catalogId.rawValue), batchId: batchId) }
        }

        func stamp(catalogId: CatalogID?, for series: SeriesRecord.ID) {
            guard let catalogId else { return }
            Task { await writer.stamp(catalogId: Int64(catalogId.rawValue), for: series) }
        }

        func owned() async -> Set<CatalogID> {
            do {
                return try await database.reader.read { db in
                    let ids = try Int64.fetchAll(
                        db,
                        sql: """
                            SELECT \(SeriesRecord.Columns.catalogId.name)
                            FROM \(SeriesRecord.databaseTableName)
                            WHERE \(SeriesRecord.Columns.inLibrary.name) = 1
                              AND \(SeriesRecord.Columns.catalogId.name) IS NOT NULL
                            """)
                    return Set(ids.map { CatalogID(rawValue: Int32($0)) })
                }
            } catch {
                AppLog.shared.log(
                    "owned set unavailable - \(error)",
                    level: .error, category: "impressions")
                return []
            }
        }
    }
}

// MARK: - Writer

extension Compositor.Impressions {
    fileprivate actor Writer {
        private let database: DatabaseClient
        private var pending: [RecommendationImpressionRecord] = []
        private var written: Set<String> = []
        private var flush: Task<Void, Never>?

        private enum Limits {
            static let window: Duration = .milliseconds(400)
            static let max = 64
        }

        init(database: DatabaseClient) {
            self.database = database
        }

        func enqueue(_ record: RecommendationImpressionRecord) {
            let key = "\(record.batchId)/\(record.catalogId)"
            guard !written.contains(key) else { return }
            written.insert(key)
            pending.append(record)

            if pending.count >= Limits.max {
                flush?.cancel()
                Task { await self.drain() }
                return
            }
            guard flush == nil else { return }
            flush = Task { [weak self] in
                try? await Task.sleep(for: Limits.window)
                await self?.drain()
            }
        }

        private func drain() async {
            flush = nil
            guard !pending.isEmpty else { return }
            let batch = pending
            pending = []
            do {
                try await database.writer.write { db in
                    for var record in batch { try record.insert(db) }
                }
                AppLog.shared.log(
                    "shown \(batch.count) - \(batch.map { "\($0.rank):\($0.catalogTitle.prefix(18))" }.joined(separator: ", "))",
                    category: "impressions")
            } catch {
                AppLog.shared.log(
                    "dropped \(batch.count) impression(s) - \(error)",
                    level: .error, category: "impressions")
            }
        }

        func tapped(catalogId: Int64, batchId: String) async {
            await drain()
            do {
                try await database.writer.write { db in
                    try db.execute(
                        sql: """
                            UPDATE \(RecommendationImpressionRecord.databaseTableName)
                            SET \(RecommendationImpressionRecord.Columns.tappedDate.name) = ?
                            WHERE \(RecommendationImpressionRecord.Columns.batchId.name) = ?
                              AND \(RecommendationImpressionRecord.Columns.catalogId.name) = ?
                              AND \(RecommendationImpressionRecord.Columns.tappedDate.name) IS NULL
                            """, arguments: [Date.now, batchId, catalogId])
                    AppLog.shared.log(
                        "tapped \(catalogId) - \(db.changesCount) row(s) updated",
                        category: "impressions")
                }
            } catch {
                AppLog.shared.log(
                    "tap not recorded - \(error)",
                    level: .error, category: "impressions")
            }
        }

        func stamp(catalogId: Int64, for series: SeriesRecord.ID) async {
            do {
                try await database.writer.write { db in
                    try db.execute(
                        sql: """
                            UPDATE \(SeriesRecord.databaseTableName)
                            SET \(SeriesRecord.Columns.catalogId.name) = ?
                            WHERE \(SeriesRecord.Columns.id.name) = ?
                              AND (\(SeriesRecord.Columns.catalogId.name) IS NULL
                                   OR \(SeriesRecord.Columns.catalogId.name) <> ?)
                            """, arguments: [catalogId, series.rawValue, catalogId])
                    if db.changesCount > 0 {
                        AppLog.shared.log(
                            "stamped series \(series.rawValue) as catalog \(catalogId)",
                            category: "impressions")
                    }
                }
            } catch {
                AppLog.shared.log(
                    "catalogId not stamped - \(error)",
                    level: .error, category: "impressions")
            }
        }
    }
}
