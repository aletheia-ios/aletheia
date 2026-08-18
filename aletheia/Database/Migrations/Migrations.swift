//
//  Migrations.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/7/2026.
//

import GRDB

enum Migrations {
    static func register(
        with migrator: inout DatabaseMigrator,
        records: [any DatabaseRecord.Type],
        views: [any ViewRecord.Type]
    ) {
        registerV1_0_0(with: &migrator, records: records, views: views)
        registerV1_0_1(with: &migrator, records: records, views: views)
        registerV1_0_2(with: &migrator)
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

    // MARK: - v1.0.2: backfill series.updatedDate from real chapter publish dates. CLOSED - do not edit

    private static func registerV1_0_2(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 0, 2).createMigrationName(
            description: "backfill_series_updatedDate")
        migrator.registerMigration(name) { db in
            try db.execute(
                sql: """
                    UPDATE series
                    SET updatedDate = (
                        SELECT MAX(c.publishedDate)
                        FROM chapter c
                        JOIN origin o ON o.id = c.originId
                        WHERE o.seriesId = series.id
                    )
                    WHERE EXISTS (
                        SELECT 1
                        FROM chapter c
                        JOIN origin o ON o.id = c.originId
                        WHERE o.seriesId = series.id
                    )
                    """)
        }
    }
}
