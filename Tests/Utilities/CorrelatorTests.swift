//
//  CorrelatorTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@MainActor
@Suite("Correlator", .timeLimit(.minutes(1)))
struct CorrelatorTests {

    private let slug = "moe.test.source"

    private func stub(_ slug: String, _ title: String) -> SeriesStub {
        SeriesStub(slug: slug, title: title, cover: nil)
    }

    @Test
    func observe() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { [slug] db in
            let source = try Seed.source(slug, in: db)
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.origin("alpha", series: series, source: source, in: db)
            return series
        }
        let correlator = Correlator(sourceSlug: slug, database: client)
        let alpha = stub("alpha", "Alpha")

        correlator.observe([alpha, stub("beta", "Beta")])

        await until { correlator.matches.count == 2 }
        #expect(correlator[alpha] == SeriesMatch(outcome: .inLibrary(series.id!), existing: nil))
        #expect(correlator[stub("beta", "Beta")]?.outcome == .unmatched)
        correlator.stop()
    }

    @Test
    func observeFollowsWrites() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { [slug] db in _ = try Seed.source(slug, in: db) }
        let correlator = Correlator(sourceSlug: slug, database: client)
        let alpha = stub("alpha", "Alpha")
        correlator.observe([alpha], immediate: false)
        await until { correlator[alpha]?.outcome == .unmatched }

        let series = try await client.writer.write { [slug] db in
            let source = try #require(
                try SourceRecord.filter(SourceRecord.Columns.slug == slug).fetchOne(db))
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.origin("alpha", series: series, source: source, in: db)
            return series
        }

        await until { correlator[alpha]?.outcome == .inLibrary(series.id!) }
        correlator.stop()
    }

    @Test
    func observeEmpty() async throws {
        let client = try DatabaseClient(inMemory: ())
        let correlator = Correlator(sourceSlug: slug, database: client)
        correlator.observe([stub("alpha", "Alpha")])
        await until { !correlator.matches.isEmpty }

        correlator.observe([])

        #expect(correlator.matches.isEmpty)
    }

    @Test
    func prime() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { [slug] db in
            let source = try Seed.source(slug, in: db)
            let series = try Seed.series(title: "Beta", in: db)
            try Seed.origin("beta", series: series, source: source, in: db)
            return series
        }
        let correlator = Correlator(sourceSlug: slug, database: client)
        await correlator.prime([stub("alpha", "Alpha")])

        await correlator.prime([stub("beta", "Beta")])

        #expect(correlator.matches.count == 2)
        #expect(correlator.matches["alpha"]?.outcome == .unmatched)
        #expect(correlator.matches["beta"]?.outcome == .inLibrary(series.id!))
    }

    @Test
    func primeEmpty() async throws {
        let client = try DatabaseClient(inMemory: ())
        let correlator = Correlator(sourceSlug: slug, database: client)

        await correlator.prime([])

        #expect(correlator.matches.isEmpty)
    }
}
