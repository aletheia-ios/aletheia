//
//  MigrationsTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 12/10/2026.
//

import Foundation
import GRDB
import Tagged
import Testing
@testable import aletheia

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
                title: "Alpha", configure: { $0.addedDate = added; $0.status = .reading }, in: db)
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
                sql: "INSERT INTO \(CollectionRecord.databaseTableName) (name, createdDate, updatedDate) VALUES ('Old', ?, ?)",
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
