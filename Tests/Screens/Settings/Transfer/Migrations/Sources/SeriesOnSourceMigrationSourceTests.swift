//
//  SeriesOnSourceMigrationSourceTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("SeriesOnSourceMigrationSource")
struct SeriesOnSourceMigrationSourceTests {

    @Test
    func listsSource() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (alpha, one, origin) = try await client.writer.write { db in
            let alpha = try Seed.source("alpha", in: db)
            let beta = try Seed.source("beta", in: db)
            let one = try Seed.series(title: "One", in: db)
            let origin = try Seed.origin("a1", series: one, source: alpha, in: db)
            try Seed.chapter(1, origin: origin, in: db)
            try Seed.chapter(2, origin: origin, in: db)
            try Seed.origin(
                "b1", series: try Seed.series(title: "Two", in: db), source: beta, in: db)
            return (alpha, one, origin)
        }
        let source = SeriesOnSourceMigrationSource(sourceSlug: "alpha", database: client)

        let entries = try await source.fetch()

        #expect(
            entries == [
                SourceMigrationEntry(
                    id: origin.id!, seriesId: one.id!, title: "One", cover: nil, chapterCount: 2,
                    coverSourceID: alpha.id?.rawValue)
            ])
    }

    @Test
    func libraryOnly() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let alpha = try Seed.source("alpha", in: db)
            try Seed.origin(
                "a1", series: try Seed.series(title: "One", inLibrary: false, in: db),
                source: alpha,
                in: db)
        }
        let source = SeriesOnSourceMigrationSource(sourceSlug: "alpha", database: client)

        let entries = try await source.fetch()

        #expect(entries.isEmpty)
    }

    @Test
    func unknownSlug() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let alpha = try Seed.source("alpha", in: db)
            try Seed.origin(
                "a1", series: try Seed.series(title: "One", in: db), source: alpha, in: db)
        }
        let source = SeriesOnSourceMigrationSource(sourceSlug: "missing", database: client)

        let entries = try await source.fetch()

        #expect(entries.isEmpty)
    }
}
