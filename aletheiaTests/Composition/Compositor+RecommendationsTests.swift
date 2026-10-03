//
//  Compositor+RecommendationsTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing
@testable import aletheia

@Suite("Compositor.Recommendations")
struct CompositorRecommendationsTests {

    private func count(_ client: DatabaseClient) throws -> Int {
        try client.reader.read { db in try SeriesRecommendationRecord.fetchCount(db) }
    }

    private func eventually(_ condition: () throws -> Bool) async rethrows -> Bool {
        for _ in 0..<400 {
            if try condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return try condition()
    }

    @Test
    func fetchMissing() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in try Seed.series(in: db) }
        let recommendations = Compositor.Recommendations(database: client)

        let cached = await recommendations.fetch(seriesId: series.id!, packId: "pack")

        #expect(cached == nil)
    }

    @Test
    func saveUpserts() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in try Seed.series(in: db) }
        let recommendations = Compositor.Recommendations(database: client)
        let first = await recommendations.save(
            seriesId: series.id!, packId: "pack", catalogId: 1, fingerprint: "old", rail: Data([1]))

        let second = await recommendations.save(
            seriesId: series.id!, packId: "pack", catalogId: nil, fingerprint: "new", rail: Data([2]))

        #expect(second?.id == first?.id)
        #expect(second?.catalogId == nil)
        #expect(second?.fingerprint == "new")
        #expect(second?.rail == Data([2]))
        #expect(try count(client) == 1)
    }

    @Test
    func fetchIsPerPack() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in try Seed.series(in: db) }
        let recommendations = Compositor.Recommendations(database: client)
        await recommendations.save(seriesId: series.id!, packId: "a", catalogId: 1, fingerprint: "a", rail: Data())
        await recommendations.save(seriesId: series.id!, packId: "b", catalogId: 2, fingerprint: "b", rail: Data())

        let a = await recommendations.fetch(seriesId: series.id!, packId: "a")
        let b = await recommendations.fetch(seriesId: series.id!, packId: "b")

        #expect(a?.fingerprint == "a")
        #expect(b?.fingerprint == "b")
    }

    @Test
    func cascadesWithSeries() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in try Seed.series(in: db) }
        let recommendations = Compositor.Recommendations(database: client)
        await recommendations.save(seriesId: series.id!, packId: "pack", catalogId: 1, fingerprint: "", rail: Data())

        _ = try await client.writer.write { db in try SeriesRecord.deleteOne(db, key: series.id!.rawValue) }

        #expect(try count(client) == 0)
    }

    @Test
    func sweepRemovesStale() async throws {
        let client = try DatabaseClient(inMemory: ())
        let fresh = try await client.writer.write { db in
            let stale = try Seed.series(in: db)
            let fresh = try Seed.series(in: db)
            var old = SeriesRecommendationRecord(
                seriesId: stale.id!, packId: "pack", catalogId: 1, fingerprint: "", rail: Data())
            old.computedDate = .now.addingTimeInterval(-4 * 24 * 60 * 60)
            try old.insert(db)
            var new = SeriesRecommendationRecord(
                seriesId: fresh.id!, packId: "pack", catalogId: 2, fingerprint: "", rail: Data())
            try new.insert(db)
            return fresh
        }
        let recommendations = Compositor.Recommendations(database: client)

        recommendations.sweep()

        #expect(try await eventually { try count(client) == 1 })
        #expect(await recommendations.fetch(seriesId: fresh.id!, packId: "pack") != nil)
    }
}
