//
//  CollectionRecordTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("CollectionRecord")
struct CollectionRecordTests {

    @Test(arguments: ["all", "All", "LIBRARY", "Uncategorised", "uncategorized", " library "])
    func reserved(name: String) throws {
        let client = try DatabaseClient(inMemory: ())

        #expect(CollectionRecord.isReserved(name))
        #expect(throws: DatabaseError.self) {
            try client.writer.write { db in try Seed.collection(name, in: db) }
        }
    }

    @Test
    func stored() throws {
        let client = try DatabaseClient(inMemory: ())
        let rule = Rule.condition(
            RuleCondition(field: .title, comparator: .contains, value: .text("a")))

        let fetched = try client.writer.write { db in
            let inserted = try Seed.collection("All Time Favourites", rule: rule, in: db)
            return try CollectionRecord.fetchOne(db, key: inserted.id!.rawValue)
        }

        #expect(Rule.decode(try #require(fetched).rule) == rule)
    }
}
