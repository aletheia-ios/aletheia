//
//  MigrationsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 12/10/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("Migrations")
struct MigrationsTests {

    private func migrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        Migrations.register(
            with: &migrator, records: DatabaseClient.allRecords, views: DatabaseClient.allViews)
        return migrator
    }

    private func database(at version: DatabaseVersion, description: String) throws
        -> (DatabaseQueue, DatabaseMigrator)
    {
        let queue = try DatabaseQueue()
        let migrator = migrator()
        try migrator.migrate(queue, upTo: version.createMigrationName(description: description))
        return (queue, migrator)
    }

    @Test
    func backfill() throws {
        let (queue, migrator) = try database(
            at: DatabaseVersion(1, 5, 1), description: "drop_recommendations")
        let added = Date(timeIntervalSince1970: 1_700_000_000)
        try queue.write { db in
            try db.drop(table: SeriesEventRecord.databaseTableName)
            try Seed.series(
                title: "Alpha",
                configure: {
                    $0.addedDate = added
                    $0.status = .reading
                }, in: db)
            try Seed.series(title: "Beta", configure: { $0.addedDate = added }, in: db)
            try Seed.series(title: "Gamma", inLibrary: false, in: db)
        }

        try migrator.migrate(queue)

        let events = try queue.read { db in
            try SeriesEventRecord.order(SeriesEventRecord.Columns.seriesTitle).fetchAll(db)
        }
        #expect(events.map(\.seriesTitle) == ["Alpha", "Beta"])
        #expect(events.map(\.kind) == [.added, .added])
        #expect(events.map(\.status) == [.reading, .planning])
        #expect(events.allSatisfy { $0.occurredDate == added })
    }

    @Test
    func undated() throws {
        let (queue, migrator) = try database(
            at: DatabaseVersion(1, 5, 1), description: "drop_recommendations")
        try queue.write { db in
            try db.drop(table: SeriesEventRecord.databaseTableName)
            try Seed.series(title: "Alpha", in: db)
        }

        try migrator.migrate(queue)

        #expect(try queue.read { try SeriesEventRecord.fetchCount($0) } == 0)
    }

    @Test
    func visibility() throws {
        let (queue, migrator) = try database(
            at: DatabaseVersion(1, 6, 0), description: "series_event")
        try queue.write { db in
            for column in ["activityVisibility", "insightsVisibility", "hideFromRecommendations"] {
                for table in [CollectionRecord.databaseTableName, SourceRecord.databaseTableName] {
                    try db.execute(sql: "ALTER TABLE \(table) DROP COLUMN \(column)")
                }
            }
            try db.execute(
                sql:
                    "INSERT INTO \(CollectionRecord.databaseTableName) (name, createdDate, updatedDate) VALUES ('Old', ?, ?)",
                arguments: [Date.now, Date.now])
            try db.execute(
                sql: """
                    INSERT INTO \(SourceRecord.databaseTableName) (slug, name, hash, baseURL, referer)
                    VALUES ('moe.test.old', 'Old', '', 'https://a.test', 'https://a.test')
                    """)
        }

        try migrator.migrate(queue)

        let (collection, source) = try queue.read { db in
            (try CollectionRecord.fetchOne(db), try SourceRecord.fetchOne(db))
        }
        #expect(collection?.activityVisibility == .unset)
        #expect(collection?.insightsVisibility == .unset)
        #expect(collection?.hideFromRecommendations == false)
        #expect(source?.activityVisibility == .unset)
        #expect(source?.insightsVisibility == .unset)
        #expect(source?.hideFromRecommendations == .unset)
    }

    @Test
    func earlySchemaUpgrade() throws {
        let (queue, migrator) = try database(
            at: DatabaseVersion(1, 0, 0), description: "initial_schema")
        try queue.write { db in
            for column in [
                "ecosystem", "externalId", "packageName", "lang", "extensionVersionCode",
            ] {
                try db.execute(
                    sql: "ALTER TABLE \(SourceRecord.databaseTableName) DROP COLUMN \(column)")
            }
            try db.execute(
                sql: "ALTER TABLE \(SourceListRecord.databaseTableName) DROP COLUMN kind")
        }

        try migrator.migrate(queue)

        let indexes = try queue.read { db in
            try db.indexes(on: SourceRecord.databaseTableName)
        }
        let names = Set(indexes.map(\.name))
        #expect(names.contains("idx_source_ecosystem_external_id"))
        #expect(names.contains("idx_source_package_name"))
    }

    @Test
    func sourceIdentityUpgrade() throws {
        let (queue, migrator) = try database(
            at: DatabaseVersion(1, 6, 4), description: "chapter_rank")
        try queue.write { db in
            for column in [
                "ecosystem", "externalId", "packageName", "lang", "extensionVersionCode",
            ] {
                try db.execute(
                    sql: "ALTER TABLE \(SourceRecord.databaseTableName) DROP COLUMN \(column)")
            }
            try db.execute(
                sql: "ALTER TABLE \(SourceListRecord.databaseTableName) DROP COLUMN kind")
            try db.execute(
                sql: """
                    INSERT INTO \(SourceRecord.databaseTableName) (slug, name, hash, baseURL, referer)
                    VALUES ('moe.test.old', 'Old', '', 'https://a.test', 'https://a.test')
                    """)
            try db.execute(
                sql: """
                    INSERT INTO \(SourceListRecord.databaseTableName) (url, name, addedDate)
                    VALUES (?, ?, ?)
                    """,
                arguments: [URL(string: "https://old.example.test/index.json")!, "Old", Date.now])
        }

        try migrator.migrate(queue)

        let (source, list, indexes) = try queue.read { db in
            (
                try SourceRecord.fetchOne(db),
                try SourceListRecord.fetchOne(db),
                try db.indexes(on: SourceRecord.databaseTableName)
            )
        }
        #expect(source?.ecosystem == SourceEcosystemID.aletheia)
        #expect(source?.externalId == nil)
        #expect(source?.packageName == nil)
        #expect(source?.lang == nil)
        #expect(source?.extensionVersionCode == nil)
        #expect(list?.kind == SourceEcosystemID.aletheia)
        let names = Set(indexes.map(\.name))
        #expect(names.contains("idx_source_ecosystem_external_id"))
        #expect(names.contains("idx_source_package_name"))
    }

    @Test
    func sourceIdentitySchemaMatchesFreshInstall() throws {
        let fresh = try DatabaseQueue()
        try self.migrator().migrate(fresh)

        let (queue, migrator) = try database(
            at: DatabaseVersion(1, 6, 4), description: "chapter_rank")
        try queue.write { db in
            for column in [
                "ecosystem", "externalId", "packageName", "lang", "extensionVersionCode",
            ] {
                try db.execute(
                    sql: "ALTER TABLE \(SourceRecord.databaseTableName) DROP COLUMN \(column)")
            }
            try db.execute(
                sql: "ALTER TABLE \(SourceListRecord.databaseTableName) DROP COLUMN kind")
        }
        try migrator.migrate(queue)

        for table in [SourceRecord.databaseTableName, SourceListRecord.databaseTableName] {
            let freshColumns = try fresh.read { db in
                try db.columns(in: table).map {
                    "\($0.name) \($0.type) \($0.isNotNull) \($0.defaultValueSQL ?? "")"
                }
            }
            let migratedColumns = try queue.read { db in
                try db.columns(in: table).map {
                    "\($0.name) \($0.type) \($0.isNotNull) \($0.defaultValueSQL ?? "")"
                }
            }
            #expect(migratedColumns == freshColumns)

            let indexSQL = """
                SELECT name || ':' || sql FROM sqlite_master
                WHERE type = 'index' AND tbl_name = ? AND sql IS NOT NULL ORDER BY name
                """
            let freshIndexes = try fresh.read { db in
                try String.fetchAll(db, sql: indexSQL, arguments: [table])
            }
            let migratedIndexes = try queue.read { db in
                try String.fetchAll(db, sql: indexSQL, arguments: [table])
            }
            #expect(migratedIndexes == freshIndexes)
        }
    }

    @Test
    func sourceIdentityAfterPriorBranch() throws {
        let (queue, migrator) = try database(
            at: DatabaseVersion(1, 6, 4), description: "chapter_rank")
        try queue.write { db in
            for column in [
                "ecosystem", "externalId", "packageName", "lang", "extensionVersionCode",
            ] {
                try db.execute(
                    sql: "ALTER TABLE \(SourceRecord.databaseTableName) DROP COLUMN \(column)")
            }
            try db.execute(
                sql: """
                    INSERT INTO \(SourceRecord.databaseTableName) (slug, name, hash, baseURL, referer)
                    VALUES ('moe.test.old', 'Old', '', 'https://a.test', 'https://a.test')
                    """)
            try db.execute(
                sql: """
                    INSERT INTO \(SourceListRecord.databaseTableName) (url, name, addedDate, kind)
                    VALUES (?, ?, ?, ?)
                    """,
                arguments: [
                    URL(string: "https://old.example.test/index.json")!, "Old", Date.now,
                    SourceEcosystemID.mihon,
                ])
            try db.execute(
                sql: "INSERT INTO grdb_migrations (identifier) VALUES (?)",
                arguments: ["v1.8.0_source_list_kind"])
        }

        try migrator.migrate(queue)

        let (source, list, applied) = try queue.read { db in
            (
                try SourceRecord.fetchOne(db),
                try SourceListRecord.fetchOne(db),
                try migrator.appliedIdentifiers(db)
            )
        }
        #expect(list?.kind == SourceEcosystemID.mihon)
        #expect(source?.ecosystem == SourceEcosystemID.aletheia)
        #expect(source?.externalId == nil)
        #expect(source?.packageName == nil)
        #expect(source?.lang == nil)
        #expect(source?.extensionVersionCode == nil)
        #expect(applied.contains("v1.6.4_source_identity"))
        #expect(applied.contains("v1.8.0_source_list_kind"))
        #expect(
            applied.compactMap(DatabaseVersion.init(migration:)).max() == DatabaseVersion(1, 8, 0))
    }

    private func database163() throws -> (DatabaseQueue, DatabaseMigrator) {
        let (queue, migrator) = try database(
            at: DatabaseVersion(1, 6, 0), description: "visibility")
        try queue.write { db in
            try db.drop(table: ChapterRankRecord.databaseTableName)
            try db.drop(view: BestChapterView.databaseTableName)
            try db.execute(
                sql:
                    "CREATE VIEW \(BestChapterView.databaseTableName) AS \(BestChapterOracle.definition)"
            )
        }
        return (queue, migrator)
    }

    @Test
    func chapterRankFill() throws {
        let (queue, migrator) = try database163()
        let series = try queue.write { db in
            let live = try Seed.source("live", in: db)
            let dead = try Seed.source("dead", disabled: true, in: db)
            let series = try Seed.series(configure: { $0.numbering = .whole }, in: db)
            let a = try Seed.origin("a", series: series, source: dead, priority: 0, in: db)
            let b = try Seed.origin("b", series: series, source: live, priority: 1, in: db)
            let c = try Seed.origin("c", series: series, source: nil, priority: 2, in: db)
            try Seed.chapter(1, origin: a, path: "file", in: db)
            try Seed.chapter(1, origin: b, progress: 1, in: db)
            try Seed.chapter(2, origin: a, in: db)
            try Seed.chapter(2, origin: b, in: db)
            try Seed.chapter(2.5, origin: b, in: db)
            try Seed.chapter(3, origin: c, path: "file", in: db)
            try Seed.chapter(4, origin: c, in: db)
            return series
        }
        let counts = """
            SELECT unreadCount, totalChapterCount, readChapterCount, lastReadChapterNumber
            FROM richful_entry_view WHERE seriesId = \(series.id!.rawValue)
            """
        let before = try queue.read { try Row.fetchOne($0, sql: counts) }

        try migrator.migrate(queue)

        try queue.read { db in
            #expect(try ChapterRankRecord.fetchCount(db) == 5)
            #expect(try BestChapterOracle.mismatches(in: db).isEmpty)
            #expect(try Row.fetchOne(db, sql: counts) == before)
            let triggers = try Set(
                String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'trigger'"))
            #expect(ChapterRankRecord.triggerNames.isSubset(of: triggers))
        }
    }

    @Test
    func chapterRankLive() throws {
        let (queue, migrator) = try database163()
        let (series, early) = try queue.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let late = try Seed.origin("late", series: series, source: source, priority: 1, in: db)
            try Seed.chapter(1, origin: late, in: db)
            return (
                series,
                try Seed.origin("early", series: series, source: source, priority: 0, in: db)
            )
        }
        try migrator.migrate(queue)

        let better = try queue.write { try Seed.chapter(1, origin: early, in: $0) }

        try queue.read { db in
            let winner = try Int64.fetchOne(
                db, sql: "SELECT chapterId FROM best_chapter WHERE seriesId = ? AND rank = 1",
                arguments: [series.id!.rawValue])
            #expect(winner == better.id!.rawValue)
            #expect(try BestChapterOracle.mismatches(in: db).isEmpty)
        }
    }

    @Test
    func chapterRankFresh() throws {
        let queue = try DatabaseQueue()

        try migrator().migrate(queue)

        try queue.read { db in
            #expect(try ChapterRankRecord.fetchCount(db) == 0)
            let triggers = try Set(
                String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'trigger'"))
            #expect(ChapterRankRecord.triggerNames.isSubset(of: triggers))
        }
    }

    @Test
    func fresh() throws {
        let queue = try DatabaseQueue()

        try migrator().migrate(queue)

        let (exists, count) = try queue.read { db in
            (
                try db.tableExists(SeriesEventRecord.databaseTableName),
                try SeriesEventRecord.fetchCount(db)
            )
        }
        #expect(exists)
        #expect(count == 0)
    }
}
