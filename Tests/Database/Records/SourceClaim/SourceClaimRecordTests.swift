//
//  SourceClaimRecordTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite("SourceClaimRecord")
struct SourceClaimRecordTests {

    private func seeded(in client: DatabaseClient) async throws {
        try await client.writer.write { db in
            try Seed.source("moe.test.old", in: db)
            try Seed.source("moe.test.first", in: db)
            try Seed.source("moe.test.second", in: db)

            var first = SourceClaimRecord(
                slug: "moe.test.old", claimantSlug: "moe.test.first",
                claimedDate: Date(timeIntervalSince1970: 1_000))
            try first.insert(db)
            var second = SourceClaimRecord(
                slug: "moe.test.old", claimantSlug: "moe.test.second",
                claimedDate: Date(timeIntervalSince1970: 2_000))
            try second.insert(db)
        }
    }

    @Test
    func latestWins() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await seeded(in: client)

        let successors = try await client.reader.read { db in
            try SourceClaimRecord.successors(in: db)
        }

        #expect(successors == ["moe.test.old": "moe.test.second"])
    }

    @Test(arguments: ["moe.test.old", "moe.test.second"])
    func deleteCascades(slug: String) async throws {
        let client = try DatabaseClient(inMemory: ())
        try await seeded(in: client)

        try await client.writer.write { db in
            _ = try SourceRecord.filter(SourceRecord.Columns.slug == slug).deleteAll(db)
        }

        let claimants = try await client.reader.read { db in
            try SourceClaimRecord.fetchAll(db).map(\.claimantSlug)
        }
        #expect(!claimants.contains("moe.test.second"))
    }
}
