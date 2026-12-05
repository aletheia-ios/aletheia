//
//  DetailsComposer+RecommendationsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite("DetailsComposer.Recommendations")
struct DetailsComposerRecommendationsTests {

    @Test
    func seed() async throws {
        let client = try DatabaseClient(inMemory: ())
        let earliest = try #require(
            Calendar(identifier: .gregorian).date(
                from: DateComponents(year: 2019, month: 3, day: 1)))
        let id = try await client.writer.write { db in
            let series = try Seed.series(title: "Omniscient Reader", in: db)
            _ = try TitleRecord.findOrCreate(
                TitleRecord(id: nil, seriesId: series.id!, metadataId: nil, value: "Alt Title"),
                in: db)
            let origin = try Seed.origin(series: series, source: try Seed.source(in: db), in: db)
            var dated = try Seed.chapter(1, origin: origin, in: db)
            dated.publishedDate = earliest
            try dated.update(db)
            var undated = try Seed.chapter(2, origin: origin, in: db)
            undated.publishedDate = .distantPast
            try undated.update(db)
            try Seed.chapter(12.5, origin: origin, in: db)
            return series.id!
        }
        let stored = try await client.reader.read { db in
            try Seed.stored(id, registry: Seed.registry(client), in: db)
        }

        let seed = DetailsComposer.Recommendations.seed(from: stored, cover: nil)

        #expect(seed.titles.first == "Omniscient Reader")
        #expect(seed.titles.contains("Alt Title"))
        #expect(seed.year == 2019)
        #expect(seed.chapters == 13)
        #expect(seed.type == .manga)
        #expect(seed.cover == nil)
    }
}
