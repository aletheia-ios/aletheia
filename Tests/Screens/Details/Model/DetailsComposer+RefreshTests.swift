//
//  DetailsComposer+RefreshTests.swift
//  Tests
//
//  Created by Angelo Carasig on 11/10/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@MainActor
@Suite("DetailsComposer.Refresh")
struct DetailsComposerRefreshTests {

    @Test
    func names() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let one = try Seed.source("moe.test.one", in: db)
            let two = try Seed.source("moe.test.two", in: db)
            try Seed.origin("y1YN", series: series, source: one, priority: 0, in: db)
            try Seed.origin("Ockd", series: series, source: one, priority: 1, in: db)
            try Seed.origin("solo", series: series, source: two, priority: 2, in: db)
            return series
        }
        let registry = Compositor.Registry(
            sources: [FakeSource(slug: "moe.test.one"), FakeSource(slug: "moe.test.two")],
            database: client)
        let authority = TrackerAuthority(
            network: NetworkService(), services: [:],
            keychain: KeychainStore(service: "moe.aletheia.tests.\(UUID())"))
        let model = DetailsComposer.Refresh(
            entry: .library(series.id!),
            refresher: Compositor.Refresh(database: client, registry: registry),
            registry: registry,
            trackers: Compositor.Trackers(database: client, authority: authority, services: [:]))
        let stored = try await client.reader.read { db in
            try Seed.stored(series.id!, registry: registry, in: db)
        }

        model.apply(stored)

        #expect(
            model.origins.map(\.name) == [
                "moe.test.one (y1YN)", "moe.test.one (Ockd)", "moe.test.two",
            ])
    }
}
