//
//  DemoTwinSources.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/12/2026.
//

#if DEBUG
    import Foundation
    import GRDB

    extension DemoLibrary {
        static func twinSources(in db: Database) throws {
            let readerSeries = """
                SELECT o.\(OriginRecord.Columns.seriesId.name) FROM \(OriginRecord.databaseTableName) o
                JOIN \(SourceRecord.databaseTableName) s ON s.\(SourceRecord.Columns.id.name) = o.\(OriginRecord.Columns.sourceId.name)
                WHERE s.\(SourceRecord.Columns.name.name) IN ('Tokyo', 'Paris')
                GROUP BY o.\(OriginRecord.Columns.seriesId.name)
                HAVING COUNT(DISTINCT s.\(SourceRecord.Columns.name.name)) = 2
                """
            let readerSources = """
                SELECT o.\(OriginRecord.Columns.sourceId.name) FROM \(OriginRecord.databaseTableName) o
                WHERE o.\(OriginRecord.Columns.seriesId.name) IN (\(readerSeries))
                """

            try db.execute(
                sql: """
                    UPDATE \(SourceRecord.databaseTableName)
                    SET \(SourceRecord.Columns.listURL.name) = ?
                    WHERE \(SourceRecord.Columns.name.name) = ?
                      AND \(SourceRecord.Columns.id.name) IN (\(readerSources))
                    """,
                arguments: ["https://lists.example/index.json", "Tokyo"])
            assert(
                db.changesCount > 0,
                "comments-twin-sources needs a reader series with Tokyo and Paris origins")

            try db.execute(
                sql: """
                    UPDATE \(SourceRecord.databaseTableName)
                    SET \(SourceRecord.Columns.name.name) = ?, \(SourceRecord.Columns.listURL.name) = ?
                    WHERE \(SourceRecord.Columns.name.name) = ?
                      AND \(SourceRecord.Columns.id.name) IN (\(readerSources))
                    """,
                arguments: ["Tokyo", "https://mirror.example/index.json", "Paris"])
            assert(
                db.changesCount > 0,
                "comments-twin-sources needs a reader series with Tokyo and Paris origins")
        }
    }
#endif
