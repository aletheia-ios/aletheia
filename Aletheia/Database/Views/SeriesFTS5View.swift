//
//  SeriesFTS5View.swift
//  Aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation
import GRDB
import Tagged

internal struct SeriesFTS5View: ViewRecord {
    let rowid: Int64

    let titles: String

    let synopses: String

    let tags: String

    static var databaseTableName: String { "series_fts" }

    static let dependsOn: [any DatabaseRecord.Type] = [
        SeriesRecord.self,
        TitleRecord.self,
        MetadataRecord.self,
        TagRecord.self,
        SeriesTagRecord.self,
    ]

    static var viewDefinition: SQLRequest<SeriesFTS5View> {
        SQLRequest(sql: "SELECT rowid, titles, synopses, tags FROM \(databaseTableName)")
    }
}

// MARK: - Database Configuration

extension SeriesFTS5View {
    static func createView(db: Database) throws {
        try db.create(virtualTable: databaseTableName, options: [.ifNotExists], using: FTS5()) {
            t in
            t.tokenizer = .unicode61(diacritics: .remove)

            t.column("titles")
            t.column("synopses")
            t.column("tags")
        }

        try db.inSavepoint {
            try createTriggers(db: db)
            return .commit
        }
    }

    private static func titlesSQL(for seriesId: String) -> String {
        """
        (SELECT COALESCE(GROUP_CONCAT(\(TitleRecord.Columns.value.name), ' | '), '')
         FROM \(TitleRecord.databaseTableName)
         WHERE seriesId = \(seriesId))
        """
    }

    private static func synopsesSQL(for seriesId: String) -> String {
        """
        (SELECT COALESCE(GROUP_CONCAT(\(MetadataRecord.Columns.synopsis.name), ' | '), '')
         FROM \(MetadataRecord.databaseTableName)
         WHERE seriesId = \(seriesId))
        """
    }

    private static func tagsSQL(for seriesId: String) -> String {
        """
        (SELECT COALESCE(GROUP_CONCAT(displayName, ' | '), '')
         FROM \(TagRecord.databaseTableName)
         JOIN \(SeriesTagRecord.databaseTableName) ON \(TagRecord.databaseTableName).id = \(SeriesTagRecord.databaseTableName).tagId
         WHERE \(SeriesTagRecord.databaseTableName).seriesId = \(seriesId))
        """
    }

    private static func createTriggers(db: Database) throws {
        try db.execute(
            sql: """
                CREATE TRIGGER IF NOT EXISTS \(databaseTableName)_series_ai
                AFTER INSERT ON \(SeriesRecord.databaseTableName)
                BEGIN
                    INSERT INTO \(databaseTableName) (rowid, titles, synopses, tags)
                    VALUES (NEW.id, '', '', '');
                END
                """)

        try db.execute(
            sql: """
                CREATE TRIGGER IF NOT EXISTS \(databaseTableName)_series_ad
                AFTER DELETE ON \(SeriesRecord.databaseTableName)
                BEGIN
                    DELETE FROM \(databaseTableName) WHERE rowid = OLD.id;
                END
                """)

        for (suffix, event, row) in [
            ("ai", "AFTER INSERT", "NEW"),
            ("au", "AFTER UPDATE OF \(TitleRecord.Columns.value.name)", "NEW"),
            ("ad", "AFTER DELETE", "OLD"),
        ] {
            try db.execute(
                sql: """
                    CREATE TRIGGER IF NOT EXISTS \(databaseTableName)_title_\(suffix)
                    \(event) ON \(TitleRecord.databaseTableName)
                    BEGIN
                        UPDATE \(databaseTableName)
                        SET titles = \(titlesSQL(for: "\(row).seriesId"))
                        WHERE rowid = \(row).seriesId;
                    END
                    """)
        }

        for (suffix, event, row) in [
            ("ai", "AFTER INSERT", "NEW"),
            ("au", "AFTER UPDATE OF \(MetadataRecord.Columns.synopsis.name)", "NEW"),
            ("ad", "AFTER DELETE", "OLD"),
        ] {
            try db.execute(
                sql: """
                    CREATE TRIGGER IF NOT EXISTS \(databaseTableName)_metadata_\(suffix)
                    \(event) ON \(MetadataRecord.databaseTableName)
                    BEGIN
                        UPDATE \(databaseTableName)
                        SET synopses = \(synopsesSQL(for: "\(row).seriesId"))
                        WHERE rowid = \(row).seriesId;
                    END
                    """)
        }

        for (suffix, event, row) in [
            ("ai", "AFTER INSERT", "NEW"),
            ("ad", "AFTER DELETE", "OLD"),
        ] {
            try db.execute(
                sql: """
                    CREATE TRIGGER IF NOT EXISTS \(databaseTableName)_seriestag_\(suffix)
                    \(event) ON \(SeriesTagRecord.databaseTableName)
                    BEGIN
                        UPDATE \(databaseTableName)
                        SET tags = \(tagsSQL(for: "\(row).seriesId"))
                        WHERE rowid = \(row).seriesId;
                    END
                    """)
        }

        try db.execute(
            sql: """
                CREATE TRIGGER IF NOT EXISTS \(databaseTableName)_tag_au
                AFTER UPDATE OF displayName ON \(TagRecord.databaseTableName)
                BEGIN
                    UPDATE \(databaseTableName)
                    SET tags = \(tagsSQL(for: "\(databaseTableName).rowid"))
                    WHERE rowid IN (
                        SELECT seriesId FROM \(SeriesTagRecord.databaseTableName) WHERE tagId = NEW.id
                    );
                END
                """)
    }

    #if DEBUG
        static let expectedTriggerNames: Set<String> = [
            "series_fts_series_ai", "series_fts_series_ad",
            "series_fts_title_ai", "series_fts_title_au", "series_fts_title_ad",
            "series_fts_metadata_ai", "series_fts_metadata_au", "series_fts_metadata_ad",
            "series_fts_seriestag_ai", "series_fts_seriestag_ad",
            "series_fts_tag_au",
        ]

        static func verifyTriggers(db: Database) throws {
            let present = try Set(
                String.fetchAll(
                    db, sql: "SELECT name FROM sqlite_master WHERE type = 'trigger'"))

            let missing = expectedTriggerNames.subtracting(present)
            guard missing.isEmpty else {
                AppLog.shared.log(
                    "search triggers missing - \(missing.sorted().joined(separator: ", "))",
                    level: .error, category: .search)
                assertionFailure(
                    "series_fts triggers missing: "
                        + missing.sorted().joined(separator: ", ")
                        + " (table rebuild drops them)"
                )
                return
            }
        }
    #endif

    static func rebuild(db: Database) throws {
        try db.execute(
            sql: "INSERT INTO \(databaseTableName)(\(databaseTableName)) VALUES('rebuild')")
    }

    static func reindex(_ ids: [SeriesRecord.ID], in db: Database) throws {
        for id in ids {
            let key = "\(id.rawValue)"
            try db.execute(
                sql: """
                    UPDATE \(databaseTableName)
                    SET titles = \(titlesSQL(for: key)),
                        synopses = \(synopsesSQL(for: key)),
                        tags = \(tagsSQL(for: key))
                    WHERE rowid = \(key)
                    """)
        }
    }
}
