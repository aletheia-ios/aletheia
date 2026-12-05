//
//  SourceRecord+IdentityTests.swift
//  Tests
//
//  Created by Angelo Carasig on 5/12/2026.
//

import Foundation
import GRDB
import Testing
@testable import Aletheia

@Suite("SourceRecord+Identity")
struct SourceRecordIdentityTests {

    @Test
    func indexes() throws {
        let client = try DatabaseClient(inMemory: ())

        try client.reader.read { db in
            let indexes = try db.indexes(on: SourceRecord.databaseTableName)

            let ecosystem = try #require(
                indexes.first { $0.name == "idx_source_ecosystem_external_id" })
            #expect(ecosystem.columns == ["ecosystem", "externalId"])
            #expect(ecosystem.isUnique)

            let packageName = try #require(
                indexes.first { $0.name == "idx_source_package_name" })
            #expect(packageName.columns == ["packageName"])
            #expect(!packageName.isUnique)

            let ecosystemSQL = try String.fetchOne(
                db, sql: "SELECT sql FROM sqlite_master WHERE type = 'index' AND name = ?",
                arguments: ["idx_source_ecosystem_external_id"])
            #expect(try #require(ecosystemSQL).contains(#"WHERE "externalId" IS NOT NULL"#))

            let packageNameSQL = try String.fetchOne(
                db, sql: "SELECT sql FROM sqlite_master WHERE type = 'index' AND name = ?",
                arguments: ["idx_source_package_name"])
            #expect(try #require(packageNameSQL).contains(#"WHERE "packageName" IS NOT NULL"#))
        }
    }

    @Test
    func duplicateMihonRejected() async throws {
        let client = try DatabaseClient(inMemory: ())

        try await client.writer.write { db in
            var first = SourceRecord(
                mihon: 42, name: "Mihon", baseURL: Seed.url, referer: Seed.url)
            try first.insert(db)

            var second = SourceRecord(
                mihon: 42, name: "Mihon", baseURL: Seed.url, referer: Seed.url)
            second.slug = "mihon-42-copy"

            #expect(throws: DatabaseError.self) {
                try second.insert(db)
            }
        }
    }

    @Test
    func nativeNullsCoexist() async throws {
        let client = try DatabaseClient(inMemory: ())

        try await client.writer.write { db in
            var first = SourceRecord(
                slug: "moe.test.one", name: "One", hash: "", baseURL: Seed.url, referer: Seed.url)
            try first.insert(db)

            var second = SourceRecord(
                slug: "moe.test.two", name: "Two", hash: "", baseURL: Seed.url, referer: Seed.url)
            try second.insert(db)
        }

        let count = try await client.reader.read { db in
            try SourceRecord.fetchCount(db)
        }
        #expect(count == 2)
    }

    @Test
    func mihonInitialiser() async throws {
        let client = try DatabaseClient(inMemory: ())

        try await client.writer.write { db in
            var row = SourceRecord(
                mihon: 42, name: "Mihon", baseURL: Seed.url, referer: Seed.url,
                packageName: "com.example.ext", lang: "zh-Hant", extensionVersionCode: 7)
            try row.insert(db)
        }

        let row = try await client.reader.read { db in
            try SourceRecord.fetchOne(db)
        }
        #expect(row?.slug == "mihon-42")
        #expect(row?.ecosystem == SourceEcosystemID.mihon)
        #expect(row?.externalId == 42)
        #expect(row?.packageName == "com.example.ext")
        #expect(row?.lang == "zh-Hant")
        #expect(row?.extensionVersionCode == 7)
        #expect(row?.hash == "")
        #expect(row?.packagePath == nil)
    }

    @Test
    func plainInitialiserStaysNative() {
        let row = SourceRecord(
            slug: "mihon-lookalike", name: "Lookalike", hash: "", baseURL: Seed.url,
            referer: Seed.url)

        #expect(row.ecosystem == SourceEcosystemID.aletheia)
        #expect(row.externalId == nil)
    }
}
