//
//  Compositor+ImpressionsTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing
@testable import aletheia

@Suite("Compositor.Impressions")
struct CompositorImpressionsTests {

    private func recommendation(_ id: Int32, title: String = "Title") -> Recommendation {
        Recommendation(
            catalogId: CatalogID(rawValue: id), row: 0, title: title, authors: [], artists: [], cover: nil,
            synopsis: nil, tags: [], classification: .Safe, publication: .Ongoing, year: nil, format: .manga,
            register: .general, score: 1.5, confidence: 0.5,
            blocks: Recommendation.Blocks(tag: 0.25, embedding: 0.5, era: 0.75))
    }

    private func rows(_ client: DatabaseClient) throws -> [RecommendationImpressionRecord] {
        try client.reader.read { db in
            try RecommendationImpressionRecord.order(RecommendationImpressionRecord.Columns.rank).fetchAll(db)
        }
    }

    private func eventually(_ condition: () throws -> Bool) async rethrows -> Bool {
        for _ in 0..<400 {
            if try condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return try condition()
    }

    private func show(
        _ impressions: Compositor.Impressions, _ recommendation: Recommendation, rank: Int, batch: String,
        seed: SeriesRecord.ID
    ) {
        impressions.shown(
            recommendation, rank: rank, batchId: batch, seed: seed, seedCatalogId: CatalogID(rawValue: 9),
            modelVersion: "v1", alreadyInLibrary: rank == 0)
    }

    @Test
    func shownDeduplicates() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seed = try await client.writer.write { db in try Seed.series(in: db) }
        let impressions = Compositor.Impressions(database: client)

        show(impressions, recommendation(1, title: "First"), rank: 0, batch: "batch", seed: seed.id!)
        show(impressions, recommendation(1, title: "First"), rank: 0, batch: "batch", seed: seed.id!)
        show(impressions, recommendation(2, title: "Second"), rank: 1, batch: "batch", seed: seed.id!)

        #expect(try await eventually { try rows(client).count == 2 })
        let written = try rows(client)
        #expect(written.map(\.catalogId) == [1, 2])
        #expect(written.map(\.catalogTitle) == ["First", "Second"])
        #expect(written.map(\.alreadyInLibrary) == [true, false])
        #expect(written[0].seedSeriesId == seed.id)
        #expect(written[0].seedCatalogId == 9)
        #expect(written[0].surface == "detailsRail")
        #expect(written[0].score == 1.5)
        #expect(written[0].blockEra == 0.75)
        #expect(written[0].tappedDate == nil)
    }

    @Test
    func separateBatches() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seed = try await client.writer.write { db in try Seed.series(in: db) }
        let impressions = Compositor.Impressions(database: client)

        show(impressions, recommendation(1), rank: 0, batch: "one", seed: seed.id!)
        show(impressions, recommendation(1), rank: 0, batch: "two", seed: seed.id!)

        #expect(try await eventually { try rows(client).count == 2 })
    }

    @Test
    func tappedMarks() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seed = try await client.writer.write { db in try Seed.series(in: db) }
        let impressions = Compositor.Impressions(database: client)
        show(impressions, recommendation(1), rank: 0, batch: "batch", seed: seed.id!)
        show(impressions, recommendation(2), rank: 1, batch: "batch", seed: seed.id!)
        try #require(try await eventually { try rows(client).count == 2 })

        impressions.tapped(catalogId: CatalogID(rawValue: 2), batchId: "batch")

        #expect(try await eventually { try rows(client).last?.tappedDate != nil })
        #expect(try rows(client).first?.tappedDate == nil)
    }

    @Test
    func ownedIsLibraryOnly() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let owned = try Seed.series(in: db)
            let browsed = try Seed.series(inLibrary: false, in: db)
            let unresolved = try Seed.series(in: db)
            for (series, catalogId) in [(owned, Int64?(11)), (browsed, 12), (unresolved, nil)] {
                var record = SeriesRecommendationRecord(
                    seriesId: series.id!, packId: "pack", catalogId: catalogId, fingerprint: "", rail: Data())
                try record.insert(db)
            }
        }
        let impressions = Compositor.Impressions(database: client)

        let owned = await impressions.owned()

        #expect(owned == [CatalogID(rawValue: 11)])
    }

    @Test
    func batchIdsAreUnique() {
        #expect(Compositor.Impressions.batch() != Compositor.Impressions.batch())
    }
}
