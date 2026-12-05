//
//  SourceSeriesCountsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite("SourceSeriesCounts")
struct SourceSeriesCountsTests {

    @Test
    func perSource() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let alpha = try Seed.source("alpha", in: db)
            let beta = try Seed.source("beta", in: db)
            try Seed.origin(
                "a1", series: try Seed.series(title: "One", in: db), source: alpha, in: db)
            try Seed.origin(
                "a2", series: try Seed.series(title: "Two", in: db), source: alpha, in: db)
            try Seed.origin(
                "b1", series: try Seed.series(title: "Three", in: db), source: beta, in: db)
        }

        let counts = await SourceSeriesCounts.load(from: client)

        #expect(counts == ["alpha": 2, "beta": 1])
    }

    @Test
    func distinctSeries() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let source = try Seed.source("alpha", in: db)
            let series = try Seed.series(title: "One", in: db)
            try Seed.origin("a1", series: series, source: source, priority: 0, in: db)
            try Seed.origin("a2", series: series, source: source, priority: 1, in: db)
        }

        let counts = await SourceSeriesCounts.load(from: client)

        #expect(counts == ["alpha": 1])
    }

    @Test
    func libraryOnly() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let source = try Seed.source("alpha", in: db)
            try Seed.origin(
                "a1", series: try Seed.series(title: "One", in: db), source: source, in: db)
            try Seed.origin(
                "a2", series: try Seed.series(title: "Two", inLibrary: false, in: db),
                source: source,
                in: db)
        }

        let counts = await SourceSeriesCounts.load(from: client)

        #expect(counts == ["alpha": 1])
    }

    @Test
    func disconnectedOrigin() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let source = try Seed.source("alpha", in: db)
            try Seed.origin(
                "a1", series: try Seed.series(title: "One", in: db), source: source, in: db)
            try Seed.origin(
                "gone", series: try Seed.series(title: "Two", in: db), source: nil, in: db)
        }

        let counts = await SourceSeriesCounts.load(from: client)

        #expect(counts == ["alpha": 1])
    }
}
