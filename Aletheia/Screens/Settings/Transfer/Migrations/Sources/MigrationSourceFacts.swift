//
//  MigrationSourceFacts.swift
//  Aletheia
//
//  Created by Angelo Carasig on 15/10/2026.
//

import Foundation
import GRDB

struct MigrationSourceFacts: Sendable {
    var series = 0
    var read = 0
    var list: URL?
}

extension MigrationSourceFacts {
    private struct Read: Decodable, FetchableRecord {
        var sourceId: SourceRecord.ID
        var read: Int
    }

    static func load(from database: DatabaseClient) async -> [String: MigrationSourceFacts] {
        let series = await SourceSeriesCounts.load(from: database)

        let facts = try? await database.reader.read { db -> [String: MigrationSourceFacts] in
            let chapter = ChapterRecord.self
            let origin = OriginRecord.self
            let seriesTable = SeriesRecord.self

            let reads = try Read.fetchAll(
                db,
                sql: """
                    SELECT o.\(origin.Columns.sourceId.name) AS sourceId, COUNT(*) AS read
                    FROM (
                        SELECT DISTINCT \(chapter.Columns.originId.name) AS originId,
                            \(chapter.Columns.number.name) AS number
                        FROM \(chapter.databaseTableName)
                        WHERE \(chapter.Columns.progress.name) >= 1
                    ) c
                    JOIN \(origin.databaseTableName) o ON o.\(origin.Columns.id.name) = c.originId
                    JOIN \(seriesTable.databaseTableName) s
                        ON s.\(seriesTable.Columns.id.name) = o.\(origin.Columns.seriesId.name)
                    WHERE s.\(seriesTable.Columns.inLibrary.name) = 1
                        AND o.\(origin.Columns.sourceId.name) IS NOT NULL
                    GROUP BY o.\(origin.Columns.sourceId.name)
                    """
            )
            let readById = Dictionary(uniqueKeysWithValues: reads.map { ($0.sourceId, $0.read) })

            return try SourceRecord.fetchAll(db).reduce(into: [:]) { map, record in
                guard let id = record.id else { return }
                map[record.slug] = MigrationSourceFacts(
                    series: series[record.slug] ?? 0,
                    read: readById[id] ?? 0,
                    list: record.listURL
                )
            }
        }

        return facts ?? [:]
    }
}
