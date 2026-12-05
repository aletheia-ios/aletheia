//
//  SourceListRecordTests.swift
//  Tests
//
//  Created by Angelo Carasig on 5/12/2026.
//

import Foundation
import GRDB
import Testing
@testable import Aletheia

@Suite("SourceListRecord")
struct SourceListRecordTests {

    @Test
    func kindDefaultsToNative() async throws {
        let url = URL(string: "https://one.example.test/index.json")!
        let record = SourceListRecord(url: url, name: "One")

        #expect(record.kind == SourceEcosystemID.aletheia)

        let client = try DatabaseClient(inMemory: ())
        let storedURL = URL(string: "https://old.example.test/index.json")!
        try await client.writer.write { db in
            try db.execute(
                sql: """
                    INSERT INTO \(SourceListRecord.databaseTableName) (url, name, addedDate)
                    VALUES (?, ?, ?)
                    """,
                arguments: [storedURL, "Old", Date.now])
        }

        let stored = try await client.reader.read { db in
            try SourceListRecord.fetchOne(db)
        }
        #expect(stored?.kind == SourceEcosystemID.aletheia)
    }

    @Test
    func nativeAndRepositories() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            var first = SourceListRecord(
                url: URL(string: "https://one.example.test/index.json")!, name: "One")
            try first.insert(db)

            var second = SourceListRecord(
                url: URL(string: "https://two.example.test/index.json")!, name: "Two",
                kind: SourceEcosystemID.aletheia)
            try second.insert(db)

            var third = SourceListRecord(
                url: URL(string: "https://three.example.test/index.json")!, name: "Three",
                kind: SourceEcosystemID.mihon)
            try third.insert(db)
        }

        let (native, repositories) = try await client.reader.read { db in
            (
                try SourceListRecord.native.fetchAll(db),
                try SourceListRecord.repositories.fetchAll(db)
            )
        }
        #expect(native.map(\.name).sorted() == ["One", "Two"])
        #expect(repositories.map(\.name) == ["Three"])
    }
}
