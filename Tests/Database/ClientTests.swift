//
//  ClientTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import GRDB
import Testing

@testable import Aletheia

@Suite("DatabaseClient")
struct ClientTests {

    @Test
    func migrated() throws {
        let client = try DatabaseClient(inMemory: ())

        let exists = try client.reader.read { db in
            try DatabaseClient.allRecords.allSatisfy { try db.tableExists($0.databaseTableName) }
        }
        #expect(exists)
    }

    @Test
    func isolated() throws {
        let first = try DatabaseClient(inMemory: ())
        let second = try DatabaseClient(inMemory: ())

        try first.writer.write {
            try $0.create(table: "probe") { $0.autoIncrementedPrimaryKey("id") }
        }

        #expect(try second.reader.read { try $0.tableExists("probe") } == false)
    }
}
