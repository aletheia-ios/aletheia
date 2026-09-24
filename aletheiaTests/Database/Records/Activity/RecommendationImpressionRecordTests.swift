//
//  RecommendationImpressionRecordTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing
@testable import aletheia

@Suite("RecommendationImpressionRecord")
struct RecommendationImpressionRecordTests {

    private func record(seed: SeriesRecord.ID, occurred: Date) -> RecommendationImpressionRecord {
        RecommendationImpressionRecord(
            catalogId: 7, catalogTitle: "Title", seedSeriesId: seed, seedCatalogId: nil, batchId: "batch", rank: 3,
            modelVersion: "v1", score: 1, confidence: 0.5, blockTag: 0.1, blockEmbedding: 0.2, blockEra: 0.3,
            alreadyInLibrary: false, occurredDate: occurred)
    }

    @Test
    func insertDefaults() throws {
        let client = try DatabaseClient(inMemory: ())
        let occurred = Date(timeIntervalSince1970: 1_767_571_200)

        let stored = try client.writer.write { db in
            let seed = try Seed.series(in: db)
            var impression = record(seed: seed.id!, occurred: occurred)
            try impression.insert(db)
            return try RecommendationImpressionRecord.fetchOne(db, key: impression.id!.rawValue)
        }

        let impression = try #require(stored)
        #expect(impression.surface == RecommendationImpressionRecord.Surface.detailsRail.rawValue)
        #expect(!impression.shuffled)
        #expect(impression.localDayKey == occurred.localDayKey)
        #expect(impression.tappedDate == nil)
    }

    @Test
    func survivesSeedDeletion() throws {
        let client = try DatabaseClient(inMemory: ())
        let seed = try client.writer.write { db in
            let seed = try Seed.series(in: db)
            var impression = record(seed: seed.id!, occurred: .now)
            try impression.insert(db)
            return seed
        }

        let count = try client.writer.write { db in
            _ = try SeriesRecord.deleteOne(db, key: seed.id!.rawValue)
            return try RecommendationImpressionRecord.fetchCount(db)
        }

        #expect(count == 1)
    }
}
