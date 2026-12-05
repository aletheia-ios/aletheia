//
//  CollectionGateTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("CollectionGate")
struct CollectionGateTests {

    private nonisolated static func collection(_ name: String, hidden: Bool, in db: Database) throws
        -> CollectionRecord
    {
        var collection = CollectionRecord(name: name, hideFromHome: hidden)
        try collection.insert(db)
        return collection
    }

    @Test
    func hiddenFromHome() throws {
        let client = try DatabaseClient(inMemory: ())
        let (hidden, both) = try client.writer.write { db in
            let secret = try Self.collection("Secret", hidden: true, in: db)
            let shelf = try Self.collection("Shelf", hidden: false, in: db)
            let hidden = try Seed.series(in: db)
            let both = try Seed.series(in: db)
            let shown = try Seed.series(in: db)
            try Seed.series(in: db)
            try Seed.member(hidden, of: secret, in: db)
            try Seed.member(both, of: secret, in: db)
            try Seed.member(both, of: shelf, in: db)
            try Seed.member(shown, of: shelf, in: db)
            return (hidden, both)
        }

        let excluded = try client.reader.read { db in try CollectionGate.hiddenFromHome(in: db) }

        #expect(excluded == [hidden.id!.rawValue, both.id!.rawValue])
    }

    @Test
    func emptyHidden() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            _ = try Self.collection("Secret", hidden: true, in: db)
            try Seed.series(in: db)
        }

        let excluded = try client.reader.read { db in try CollectionGate.hiddenFromHome(in: db) }

        #expect(excluded.isEmpty)
    }
}
