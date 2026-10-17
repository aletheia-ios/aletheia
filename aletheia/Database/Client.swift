//
//  Client.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/7/2026.
//

import Foundation
import GRDB

final class DatabaseClient: Sendable {
    #if DEBUG
        static let client = (try? DatabaseClient()) ?? preview
    #else
        static let client = try! DatabaseClient()
    #endif

    let reader: DatabaseReader
    let writer: DatabaseWriter
    private let migrator: DatabaseMigrator

    private static let path: URL = Constants.Paths.database

    static let traceFlag = "AletheiaSQLTrace"

    static let allRecords: [any DatabaseRecord.Type] = [
        SeriesRecord.self,
        SourceRecord.self,
        ScanlatorRecord.self,
        AuthorRecord.self,
        TagRecord.self,
        CollectionRecord.self,
        OriginRecord.self,
        SeriesTrackerRecord.self,
        MetadataRecord.self,
        CoverRecord.self,
        TitleRecord.self,
        SeriesTagRecord.self,
        SeriesAuthorRecord.self,
        SeriesCollectionRecord.self,
        ChapterRecord.self,
        ChapterRankRecord.self,
        OriginScanlatorPriorityRecord.self,
        SeriesLanguagePriorityRecord.self,
        ReadingEventRecord.self,
        ReadingSessionRecord.self,
        SeriesEventRecord.self,
        PanelBookmarkRecord.self,
        SourceListRecord.self,
        SourceSettingRecord.self,
        SourceClaimRecord.self,
    ]

    static let allViews: [any ViewRecord.Type] = [
        BestChapterView.self,
        EntryView.self,
        RichfulEntryView.self,
        SeriesFTS5View.self,
    ]

    private static var configuration: Configuration {
        var config = Configuration()
        config.label = "Aletheia"
        config.foreignKeysEnabled = true

        config.prepareDatabase { db in
            try db.execute(sql: "PRAGMA synchronous = NORMAL")
            try db.execute(sql: "PRAGMA wal_autocheckpoint = 2000")
            try db.execute(sql: "PRAGMA cache_size = -4000")

            if UserDefaults.standard.bool(forKey: Self.traceFlag) {
                db.trace(options: .profile) { event in
                    if case .profile(let statement, let duration) = event {
                        Signposts.statement(statement.sql, seconds: duration)
                    }
                }
            }
        }

        #if DEBUG
            config.publicStatementArguments = true
        #endif

        return config
    }

    init() throws {
        let pool = try DatabasePool(
            path: DatabaseClient.path.path(),
            configuration: DatabaseClient.configuration
        )

        var migrator = DatabaseMigrator()
        #if DEBUG
        #endif
        Migrations.register(
            with: &migrator, records: DatabaseClient.allRecords, views: DatabaseClient.allViews)
        try migrator.migrate(pool)

        #if DEBUG
            try pool.read { db in
                try SeriesFTS5View.verifyTriggers(db: db)
                try ChapterRankRecord.verifyTriggers(db: db)
            }
            DatabaseClient.verifyVersioning(migrator)
        #endif

        self.reader = pool
        self.writer = pool
        self.migrator = migrator
    }

    #if DEBUG
        private static func verifyVersioning(_ migrator: DatabaseMigrator) {
            guard
                let newest = migrator.migrations.compactMap(DatabaseVersion.init(migration:)).max(),
                let app = DatabaseVersion(marketing: Constants.App.version)
            else { return }

            guard newest <= app else {
                assertionFailure(
                    "migration \(newest.description) > MARKETING_VERSION \(Constants.App.version), "
                        + "bump the version or rename the migration"
                )
                return
            }
        }
    #endif

    func appliedSchema() throws -> DatabaseVersion? {
        try reader.read { db in
            try migrator.appliedIdentifiers(db)
                .compactMap(DatabaseVersion.init(migration:))
                .max()
        }
    }

    #if DEBUG
        static let preview: DatabaseClient = try! DatabaseClient(inMemory: ())

        init(inMemory: Void) throws {
            let queue = try DatabaseQueue(configuration: DatabaseClient.configuration)

            var migrator = DatabaseMigrator()
            Migrations.register(
                with: &migrator, records: DatabaseClient.allRecords, views: DatabaseClient.allViews)
            try migrator.migrate(queue)
            try queue.read { db in
                try SeriesFTS5View.verifyTriggers(db: db)
                try ChapterRankRecord.verifyTriggers(db: db)
            }

            self.reader = queue
            self.writer = queue
            self.migrator = migrator
        }
    #endif
}
