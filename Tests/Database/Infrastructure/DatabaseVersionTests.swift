//
//  DatabaseVersionTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing

@testable import Aletheia

@Suite("DatabaseVersion")
struct DatabaseVersionTests {

    @Test
    func migrationName() throws {
        let version = try #require(DatabaseVersion(migration: "v1.0.1_index_optimizations"))

        #expect(version == DatabaseVersion(1, 0, 1))
    }

    @Test(arguments: ["1.0.1_x", "v1.0_x", "vA.B.C", "v1.0.1.2_x", "", "v_x"])
    func migrationRejects(name: String) {
        let version = DatabaseVersion(migration: name)

        #expect(version == nil)
    }

    @Test(arguments: [("1.2", DatabaseVersion(1, 2, 0)), ("1.2.3", DatabaseVersion(1, 2, 3))])
    func marketing(string: String, expected: DatabaseVersion) {
        let version = DatabaseVersion(marketing: string)

        #expect(version == expected)
    }

    @Test(arguments: ["1", "1.2.3.4", ""])
    func marketingRejects(string: String) {
        let version = DatabaseVersion(marketing: string)

        #expect(version == nil)
    }

    @Test
    func ordering() {
        let versions = [
            DatabaseVersion(2, 0, 0), DatabaseVersion(1, 0, 10), DatabaseVersion(1, 2, 0),
            DatabaseVersion(1, 0, 2),
        ]

        let sorted = versions.sorted()

        #expect(
            sorted == [
                DatabaseVersion(1, 0, 2), DatabaseVersion(1, 0, 10), DatabaseVersion(1, 2, 0),
                DatabaseVersion(2, 0, 0),
            ])
    }

    @Test
    func createMigrationName() {
        let name = DatabaseVersion(1, 0, 1).createMigrationName(description: "index optimizations")

        #expect(name == "v1.0.1_index_optimizations")
        #expect(DatabaseVersion(migration: name) == DatabaseVersion(1, 0, 1))
    }

    @Test
    func sourceIdentityMigrationName() throws {
        let version = try #require(DatabaseVersion(migration: "v1.6.4_source_identity"))

        #expect(version == DatabaseVersion(1, 6, 4))
    }

    @Test
    func appliedSchema() throws {
        let client = try DatabaseClient(inMemory: ())

        let applied = try client.appliedSchema()

        #expect(applied == DatabaseVersion(1, 6, 4))
    }
}
