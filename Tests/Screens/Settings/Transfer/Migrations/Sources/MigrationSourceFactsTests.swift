//
//  MigrationSourceFactsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 15/10/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite("MigrationSourceFacts")
struct MigrationSourceFactsTests {

    @Test
    func readPerSource() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let alpha = try Seed.source("alpha", in: db)
            let beta = try Seed.source("beta", in: db)
            let one = try Seed.origin(
                "a1", series: try Seed.series(title: "One", in: db), source: alpha, in: db)
            let two = try Seed.origin(
                "b1", series: try Seed.series(title: "Two", in: db), source: beta, in: db)
            try Seed.chapter(1, origin: one, progress: 1, in: db)
            try Seed.chapter(2, origin: one, progress: 1, in: db)
            try Seed.chapter(3, origin: one, progress: 0.5, in: db)
            try Seed.chapter(1, origin: two, progress: 1, in: db)
        }

        let facts = await MigrationSourceFacts.load(from: client)

        #expect(facts["alpha"]?.series == 1)
        #expect(facts["alpha"]?.read == 2)
        #expect(facts["beta"]?.read == 1)
    }

    @Test
    func distinctNumbers() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let source = try Seed.source("alpha", in: db)
            let origin = try Seed.origin(
                "a1", series: try Seed.series(title: "One", in: db), source: source, in: db)
            try Seed.chapter(1, origin: origin, language: .english, progress: 1, in: db)
            try Seed.chapter(1, origin: origin, language: .japanese, progress: 1, in: db)
        }

        let facts = await MigrationSourceFacts.load(from: client)

        #expect(facts["alpha"]?.read == 1)
    }

    @Test
    func libraryOnly() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let source = try Seed.source("alpha", in: db)
            let origin = try Seed.origin(
                "a1", series: try Seed.series(title: "One", inLibrary: false, in: db),
                source: source,
                in: db)
            try Seed.chapter(1, origin: origin, progress: 1, in: db)
        }

        let facts = await MigrationSourceFacts.load(from: client)

        #expect(facts["alpha"]?.series == 0)
        #expect(facts["alpha"]?.read == 0)
    }

    @Test
    func list() async throws {
        let list = try #require(URL(string: "https://example.com/index.json"))
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            var listed = try Seed.source("alpha", in: db)
            listed.listURL = list
            try listed.update(db)
            try Seed.source("beta", in: db)
        }

        let facts = await MigrationSourceFacts.load(from: client)

        #expect(facts["alpha"]?.list == list)
        #expect(facts["beta"] != nil)
        #expect(facts["beta"]?.list == nil)
    }
}
