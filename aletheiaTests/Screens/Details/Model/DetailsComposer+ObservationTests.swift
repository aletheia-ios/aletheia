//
//  DetailsComposer+ObservationTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Foundation
import GRDB
import Tagged
import Testing
@testable import aletheia

@MainActor
@Suite("DetailsComposer+Observation")
struct DetailsComposerObservationTests {

    @Test
    func resetUnavailable() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.origin(series: series, source: try Seed.source(in: db), in: db)
            return series
        }
        let stored = try await client.reader.read { db in
            try Seed.stored(series.id!, registry: Seed.registry(client), in: db)
        }
        let composer = Seed.composer(.library(series.id!), in: client)
        composer.seriesId = series.id
        composer.sources.apply(stored)

        await composer.resetSeries()

        let kept = try await client.reader.read { db in
            try SeriesRecord.fetchOne(db, key: series.id!.rawValue)
        }
        #expect(composer.failure == nil)
        #expect(composer.actionFailure?.title == "Source Unavailable")
        #expect(kept != nil)
    }
}
