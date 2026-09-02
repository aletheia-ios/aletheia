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
        registerV1_0_3(with: &migrator)
        registerV1_0_4(with: &migrator)
        registerV1_1_0(with: &migrator)
        registerV1_1_1(with: &migrator)
        registerV1_1_2(with: &migrator)
        registerV1_1_3(with: &migrator)
        registerV1_1_4(with: &migrator)
        registerV1_1_5(with: &migrator)
        registerV1_2_0(with: &migrator)
        registerV1_2_1(with: &migrator)
        registerV1_2_1_bestChapterFlattenable(with: &migrator)
    }

    private static func addColumn(
        _ column: String,
        to table: String,
        in db: Database,
        sql: String
    ) throws {
        guard try !db.columns(in: table).contains(where: { $0.name == column }) else { return }
        try db.execute(sql: sql)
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

    // MARK: - v1.0.3: series_recommendation, drop series.catalogId. CLOSED - do not edit

    private static func registerV1_0_3(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 0, 3).createMigrationName(
            description: "series_recommendation")
        migrator.registerMigration(name, foreignKeyChecks: .deferred) { db in
            try db.execute(
                sql: """
                    CREATE TABLE series_new (
                        id INTEGER PRIMARY KEY AUTOINCREMENT,
                        preferredTitleId INTEGER REFERENCES title(id) ON DELETE SET NULL,
                        preferredCoverId INTEGER REFERENCES cover(id) ON DELETE SET NULL,
                        preferredSynopsisId INTEGER REFERENCES metadata(id) ON DELETE SET NULL,
                        preferredClassificationId INTEGER REFERENCES metadata(id) ON DELETE SET NULL,
                        preferredPublicationId INTEGER REFERENCES metadata(id) ON DELETE SET NULL,
                        inLibrary BOOLEAN NOT NULL DEFAULT 0,
                        status TEXT NOT NULL DEFAULT 'planning',
                        addedDate DATETIME NOT NULL,
                        updatedDate DATETIME NOT NULL,
                        lastFetchedDate DATETIME NOT NULL,
                        lastReadDate DATETIME NOT NULL,
                        orientation TEXT NOT NULL,
                        showAllChapters BOOLEAN NOT NULL DEFAULT 0,
                        showHalfChapters BOOLEAN NOT NULL DEFAULT 1
                    )
                    """)

            try db.execute(
                sql: """
                    INSERT INTO series_new (
                        id, preferredTitleId, preferredCoverId, preferredSynopsisId,
                        preferredClassificationId, preferredPublicationId, inLibrary, status,
                        addedDate, updatedDate, lastFetchedDate, lastReadDate, orientation,
                        showAllChapters, showHalfChapters
                    )
                    SELECT
                        id, preferredTitleId, preferredCoverId, preferredSynopsisId,
                        preferredClassificationId, preferredPublicationId, inLibrary, status,
                        addedDate, updatedDate, lastFetchedDate, lastReadDate, orientation,
                        showAllChapters, showHalfChapters
                    FROM series
                    """)

            try db.execute(sql: "DROP TABLE series")
            try db.execute(sql: "ALTER TABLE series_new RENAME TO series")

            try db.create(index: "idx_series_inLibrary", on: "series", columns: ["inLibrary"])
            try db.create(
                index: "idx_series_addedDate_id", on: "series", columns: ["addedDate", "id"])
            try db.create(
                index: "idx_series_updatedDate_id", on: "series", columns: ["updatedDate", "id"])
            try db.create(
                index: "idx_series_lastReadDate_id", on: "series", columns: ["lastReadDate", "id"])

            try SeriesRecommendationRecord.createTable(db: db)
            try SeriesRecommendationRecord.createIndexes(db: db)
        }
    }

    // MARK: - v1.0.4: reserve "uncategorised"/"uncategorized" as collection names. CLOSED - do not edit

    private static func registerV1_0_4(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 0, 4).createMigrationName(
            description: "reserve_uncategorised_collection_name")
        migrator.registerMigration(name, foreignKeyChecks: .deferred) { db in
            try db.execute(
                sql: """
                    CREATE TABLE collection_new (
                        id INTEGER PRIMARY KEY AUTOINCREMENT,
                        name TEXT NOT NULL COLLATE swiftLocalizedCaseInsensitiveCompare,
                        description TEXT,
                        createdDate DATETIME NOT NULL,
                        updatedDate DATETIME NOT NULL,
                        CHECK (TRIM(LOWER(name)) NOT IN (
                            'all', 'library', 'uncategorised', 'uncategorized'
                        ))
                    )
                    """)

            try db.execute(
                sql: """
                    INSERT INTO collection_new (id, name, description, createdDate, updatedDate)
                    SELECT id, name, description, createdDate, updatedDate FROM collection
                    """)

            try db.execute(sql: "DROP TABLE collection")
            try db.execute(sql: "ALTER TABLE collection_new RENAME TO collection")

            try db.create(index: "idx_collection_name", on: "collection", columns: ["name"])
        }
    }

    // MARK: - v1.1.0: collection/source privacy settings. CLOSED - do not edit

    private static func registerV1_1_0(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 1, 0).createMigrationName(
            description: "collection_source_privacy_settings")
        migrator.registerMigration(name) { db in
            try addColumn(
                "hideFromHome", to: "collection", in: db,
                sql: """
                    ALTER TABLE collection ADD COLUMN hideFromHome BOOLEAN NOT NULL DEFAULT 0
                    """)
            try addColumn(
                "requiresFaceId", to: "collection", in: db,
                sql: """
                    ALTER TABLE collection ADD COLUMN requiresFaceId BOOLEAN NOT NULL DEFAULT 0
                    """)
            try addColumn(
                "hideFromSearch", to: "source", in: db,
                sql: """
                    ALTER TABLE source ADD COLUMN hideFromSearch TEXT NOT NULL DEFAULT 'unset'
                    """)
            try addColumn(
                "requiresFaceId", to: "source", in: db,
                sql: """
                    ALTER TABLE source ADD COLUMN requiresFaceId BOOLEAN NOT NULL DEFAULT 0
                    """)
        }
    }

    // MARK: - v1.1.1: panel_bookmark. CLOSED - do not edit

    private static func registerV1_1_1(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 1, 1).createMigrationName(description: "panel_bookmark")
        migrator.registerMigration(name) { db in
            try PanelBookmarkRecord.createTable(db: db)
            try PanelBookmarkRecord.createIndexes(db: db)
        }
    }

    // MARK: - v1.1.2: backfill orphaned chapter read state. CLOSED - do not edit

    private static func registerV1_1_2(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 1, 2).createMigrationName(
            description: "backfill_chapter_read_state")
        migrator.registerMigration(name) { db in
            try db.execute(
                sql: """
                    WITH best AS (
                        SELECT o.seriesId AS seriesId,
                               c.number AS number,
                               MAX(c.progress) AS progress
                        FROM chapter c
                        JOIN origin o ON o.id = c.originId
                        GROUP BY o.seriesId, c.number
                        HAVING MAX(c.progress) > 0
                    )
                    UPDATE chapter
                    SET progress = (
                        SELECT b.progress FROM best b
                        JOIN origin o ON o.id = chapter.originId
                        WHERE b.seriesId = o.seriesId AND b.number = chapter.number
                    )
                    WHERE EXISTS (
                        SELECT 1 FROM best b
                        JOIN origin o ON o.id = chapter.originId
                        WHERE b.seriesId = o.seriesId
                          AND b.number = chapter.number
                          AND b.progress > chapter.progress
                    )
                    """)

            try db.execute(
                sql: """
                    UPDATE chapter
                    SET lastReadDate = (
                        SELECT c2.lastReadDate
                        FROM chapter c2
                        JOIN origin o2 ON o2.id = c2.originId
                        JOIN origin o ON o.id = chapter.originId
                        WHERE o2.seriesId = o.seriesId
                          AND c2.number = chapter.number
                          AND c2.lastReadDate IS NOT NULL
                        ORDER BY c2.progress DESC, c2.lastReadDate DESC
                        LIMIT 1
                    )
                    WHERE chapter.lastReadDate IS NULL
                      AND chapter.progress > 0
                    """)
        }
    }

    // MARK: - v1.1.3: restore the series_fts triggers v1.0.3 dropped. CLOSED - do not edit

    private static func registerV1_1_3(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 1, 3).createMigrationName(
            description: "restore_series_fts_triggers")
        migrator.registerMigration(name) { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER IF NOT EXISTS series_fts_series_ai
                    AFTER INSERT ON series
                    BEGIN
                        INSERT INTO series_fts (rowid, titles, synopses, tags)
                        VALUES (NEW.id, '', '', '');
                    END
                    """)

            try db.execute(
                sql: """
                    CREATE TRIGGER IF NOT EXISTS series_fts_series_ad
                    AFTER DELETE ON series
                    BEGIN
                        DELETE FROM series_fts WHERE rowid = OLD.id;
                    END
                    """)

            try db.execute(sql: "DELETE FROM series_fts")

            try db.execute(
                sql: """
                    INSERT INTO series_fts (rowid, titles, synopses, tags)
                    SELECT
                        s.id,
                        COALESCE((SELECT GROUP_CONCAT(value, ' | ')
                                  FROM title WHERE seriesId = s.id), ''),
                        COALESCE((SELECT GROUP_CONCAT(synopsis, ' | ')
                                  FROM metadata WHERE seriesId = s.id), ''),
                        COALESCE((SELECT GROUP_CONCAT(t.displayName, ' | ')
                                  FROM tag t
                                  JOIN series_tag st ON t.id = st.tagId
                                  WHERE st.seriesId = s.id), '')
                    FROM series s
                    """)
        }
    }

    // MARK: - v1.1.4: per-series chapter numbering and sort. CLOSED - do not edit

    private static func registerV1_1_4(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 1, 4).createMigrationName(
            description: "chapter_numbering_and_sort")
        migrator.registerMigration(name) { db in
            try addColumn(
                "numbering", to: "series", in: db,
                sql: """
                    ALTER TABLE series ADD COLUMN numbering TEXT NOT NULL DEFAULT 'all'
                    """)
            try addColumn(
                "chapterSort", to: "series", in: db,
                sql: """
                    ALTER TABLE series
                    ADD COLUMN chapterSort TEXT NOT NULL DEFAULT 'numberDescending'
                    """)

            try db.execute(
                sql: "UPDATE series SET numbering = 'whole' WHERE showHalfChapters = 0")

            try BestChapterView.rebuild(db: db)
            try EntryView.rebuild(db: db)
            try RichfulEntryView.rebuild(db: db)
        }
    }

    // MARK: - v1.1.5: per-collection sort and library order. CLOSED - do not edit

    private static func registerV1_1_5(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 1, 5).createMigrationName(
            description: "collection_sort_and_order")
        migrator.registerMigration(name) { db in
            try addColumn(
                "sort", to: "collection", in: db,
                sql: """
                    ALTER TABLE collection ADD COLUMN sort TEXT NOT NULL DEFAULT 'added'
                    """)
            try addColumn(
                "sortAscending", to: "collection", in: db,
                sql: """
                    ALTER TABLE collection
                    ADD COLUMN sortAscending BOOLEAN NOT NULL DEFAULT 0
                    """)
            try addColumn(
                "order", to: "collection", in: db,
                sql: """
                    ALTER TABLE collection ADD COLUMN "order" INTEGER NOT NULL DEFAULT 0
                    """)

            try db.execute(
                sql: """
                    UPDATE collection SET "order" = (
                        SELECT rn - 1 FROM (
                            SELECT id, ROW_NUMBER() OVER (ORDER BY name) AS rn
                            FROM collection
                        ) AS ordered
                        WHERE ordered.id = collection.id
                    )
                    """)
        }
    }

    // MARK: - v1.2.0: collection rule, per-collection update skipping

    private static func registerV1_2_0(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 2, 0).createMigrationName(description: "collection_rule")
        migrator.registerMigration(name) { db in
            try addColumn(
                "rule", to: "collection", in: db,
                sql: """
                    ALTER TABLE collection ADD COLUMN rule BLOB
                    """)
            try addColumn(
                "skipChapterUpdates", to: "collection", in: db,
                sql: """
                    ALTER TABLE collection
                    ADD COLUMN skipChapterUpdates BOOLEAN NOT NULL DEFAULT 0
                    """)
        }
    }

    // MARK: - v1.2.1: smart filters can be switched off

    private static func registerV1_2_1(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 2, 1).createMigrationName(description: "collection_rule_enabled")
        migrator.registerMigration(name) { db in
            try addColumn(
                "ruleEnabled", to: "collection", in: db,
                sql: """
                    ALTER TABLE collection
                    ADD COLUMN ruleEnabled BOOLEAN NOT NULL DEFAULT 1
                    """)
        }
    }

    // MARK: - v1.2.1: best_chapter stops using a window function

    private static func registerV1_2_1_bestChapterFlattenable(
        with migrator: inout DatabaseMigrator
    ) {
        let name = DatabaseVersion(1, 2, 1).createMigrationName(
            description: "best_chapter_flattenable")
        migrator.registerMigration(name) { db in
            try BestChapterView.rebuild(db: db)
            try EntryView.rebuild(db: db)
            try RichfulEntryView.rebuild(db: db)

            try BestChapterView.createIndexes(db: db)
        }
    }
}
