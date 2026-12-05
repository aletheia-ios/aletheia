//
//  DisconnectedOriginMigrationSourceTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite("DisconnectedOriginMigrationSource")
struct DisconnectedOriginMigrationSourceTests {

    @Test
    func disconnectedOnly() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (two, origin) = try await client.writer.write { db in
            let alpha = try Seed.source("alpha", in: db)
            try Seed.origin(
                "a1", series: try Seed.series(title: "One", in: db), source: alpha, in: db)
            let two = try Seed.series(title: "Two", in: db)
            let origin = try Seed.origin("gone", series: two, source: nil, in: db)
            return (two, origin)
        }
        let source = DisconnectedOriginMigrationSource(database: client)

        let entries = try await source.fetch()

        #expect(
            entries == [
                SourceMigrationEntry(id: origin.id!, seriesId: two.id!, title: "Two", cover: nil)
            ])
    }

    @Test
    func attachedSources() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let alpha = try Seed.source("alpha", in: db)
            let series = try Seed.series(title: "One", in: db)
            try Seed.origin("a1", series: series, source: alpha, in: db)
            try Seed.origin("gone", series: series, source: nil, in: db)
        }
        let source = DisconnectedOriginMigrationSource(database: client)

        let entries = try await source.fetch()

        #expect(entries.map(\.attachedSourceSlugs) == [["alpha"]])
    }

    @Test
    func libraryOnly() async throws {
        let client = try DatabaseClient(inMemory: ())
        _ = try await client.writer.write { db in
            try Seed.origin(
                "gone", series: try Seed.series(title: "One", inLibrary: false, in: db),
                source: nil,
                in: db)
        }
        let source = DisconnectedOriginMigrationSource(database: client)

        let entries = try await source.fetch()

        #expect(entries.isEmpty)
    }
}
