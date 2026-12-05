//
//  Migrations.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/7/2026.
//

import Foundation
import GRDB
import Tagged

enum Migrations {
    static func register(
        with migrator: inout DatabaseMigrator,
        records: [any DatabaseRecord.Type],
        views: [any ViewRecord.Type]
    ) {
        registerV1_0_0(with: &migrator, records: records, views: views)
        registerV1_0_1(with: &migrator, records: records, views: views)
        registerV1_5_1_dropRecommendations(with: &migrator)
        registerV1_6_0_seriesEvent(with: &migrator)
        registerV1_6_0_visibility(with: &migrator)
        registerV1_6_4_chapterRank(with: &migrator)
        registerV1_6_4_sourceIdentity(with: &migrator)
    }

    // MARK: - v1.0.0: initial schema (all tables + views). CLOSED - do not edit

    private static func registerV1_0_0(
        with migrator: inout DatabaseMigrator,
        records: [any DatabaseRecord.Type],
        views: [any ViewRecord.Type]
    ) {
        let name = DatabaseVersion(1, 0, 0).createMigrationName(description: "initial_schema")
        migrator.registerMigration(name) { db in
            for record in records {
                try record.createTable(db: db)
            }
            for view in views {
                try view.createView(db: db)
            }
        }
    }

    // MARK: - v1.0.1: index optimizations. CLOSED - do not edit

    private static func registerV1_0_1(
        with migrator: inout DatabaseMigrator,
        records: [any DatabaseRecord.Type],
        views: [any ViewRecord.Type]
    ) {
        let name = DatabaseVersion(1, 0, 1).createMigrationName(description: "index_optimizations")
        migrator.registerMigration(name) { db in
            for record in records {
                try record.createIndexes(db: db)
            }
            for view in views {
                try view.createIndexes(db: db)
            }
        }
    }

    private static func registerV1_5_1_dropRecommendations(with migrator: inout DatabaseMigrator) {
        let name = DatabaseVersion(1, 5, 1).createMigrationName(description: "drop_recommendations")
        migrator.registerMigration(name) { db in
            try db.execute(sql: "DROP TABLE IF EXISTS recommendation_impression")
            try db.execute(sql: "DROP TABLE IF EXISTS series_recommendation")
        }
    }

    private static func registerV1_6_0_seriesEvent(with migrator: inout DatabaseMigrator) {
        let name = DatabaseVersion(1, 6, 0).createMigrationName(description: "series_event")
        migrator.registerMigration(name) { db in
            try SeriesEventRecord.createTable(db: db)
            try SeriesEventRecord.createIndexes(db: db)

            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT \(EntryView.Columns.seriesId.name) AS seriesId,
                           \(EntryView.Columns.title.name) AS title,
                           \(EntryView.Columns.status.name) AS status,
                           \(EntryView.Columns.addedDate.name) AS addedDate
                    FROM \(EntryView.databaseTableName)
                    WHERE \(EntryView.Columns.inLibrary.name) = 1
                      AND \(EntryView.Columns.addedDate.name) > ?
                    """,
                arguments: [Date.distantPast]
            )

            for row in rows {
                var event = SeriesEventRecord(
                    kind: .added,
                    seriesId: SeriesRecord.ID(rawValue: row["seriesId"]),
                    seriesTitle: row["title"],
                    status: Status(rawValue: row["status"]) ?? .planning,
                    occurredDate: row["addedDate"]
                )
                try event.insert(db)
            }
        }
    }

    private static func registerV1_6_0_visibility(with migrator: inout DatabaseMigrator) {
        let name = DatabaseVersion(1, 6, 0).createMigrationName(description: "visibility")
        migrator.registerMigration(name) { db in
            let unset = Visibility.unset.rawValue
            let collection = CollectionRecord.Columns.self
            let source = SourceRecord.Columns.self

            try add(collection.activityVisibility, to: CollectionRecord.databaseTableName, in: db) {
                $0.notNull().defaults(to: unset)
            }
            try add(collection.insightsVisibility, to: CollectionRecord.databaseTableName, in: db) {
                $0.notNull().defaults(to: unset)
            }
            try add(
                collection.hideFromRecommendations, as: .boolean,
                to: CollectionRecord.databaseTableName, in: db
            ) {
                $0.notNull().defaults(to: false)
            }

            for column in [
                source.activityVisibility, source.insightsVisibility,
                source.hideFromRecommendations,
            ] {
                try add(column, to: SourceRecord.databaseTableName, in: db) {
                    $0.notNull().defaults(to: unset)
                }
            }
        }
    }

    private static func registerV1_6_4_chapterRank(with migrator: inout DatabaseMigrator) {
        let name = DatabaseVersion(1, 6, 4).createMigrationName(description: "chapter_rank")
        migrator.registerMigration(name) { db in
            try ChapterRankRecord.createTable(db: db)
            try ChapterRankRecord.createIndexes(db: db)
            try ChapterRankRecord.createTriggers(db: db)
            try ChapterRankRecord.refill(db: db)

            try BestChapterView.rebuild(db: db)
            try EntryView.rebuild(db: db)
            try RichfulEntryView.rebuild(db: db)
        }
    }

    private static func registerV1_6_4_sourceIdentity(with migrator: inout DatabaseMigrator) {
        let name = DatabaseVersion(1, 6, 4).createMigrationName(description: "source_identity")
        migrator.registerMigration(name) { db in
            let source = SourceRecord.Columns.self

            try add(source.ecosystem, to: SourceRecord.databaseTableName, in: db) {
                $0.notNull().defaults(to: SourceEcosystemID.aletheia)
            }
            try add(
                source.externalId, as: .integer, to: SourceRecord.databaseTableName, in: db
            ) { _ in }
            try add(
                source.extensionVersionCode, as: .integer, to: SourceRecord.databaseTableName,
                in: db
            ) { _ in }
            try add(source.packageName, to: SourceRecord.databaseTableName, in: db) { _ in }
            try add(source.lang, to: SourceRecord.databaseTableName, in: db) { _ in }
            try add(
                SourceListRecord.Columns.kind, to: SourceListRecord.databaseTableName, in: db
            ) {
                $0.notNull().defaults(to: SourceEcosystemID.aletheia)
            }

            try SourceRecord.createIndexes(db: db)
        }
    }

    private static func add(
        _ column: Column,
        as type: Database.ColumnType = .text,
        to table: String,
        in db: Database,
        define: (ColumnDefinition) -> Void
    ) throws {
        guard try !db.columns(in: table).contains(where: { $0.name == column.name }) else { return }
        try db.alter(table: table) { t in
            define(t.add(column: column.name, type))
        }
    }
}
