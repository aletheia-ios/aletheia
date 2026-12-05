//
//  DetailsStored.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

extension Seed {
    static func registry(_ client: DatabaseClient) -> Compositor.Registry {
        Compositor.Registry(sources: [], database: client)
    }

    @MainActor
    static func composer(
        _ entry: SeriesEntry, sources: [Source] = [], in client: DatabaseClient
    ) -> DetailsComposer {
        let registry = Compositor.Registry(sources: sources, database: client)
        let authority = TrackerAuthority(
            network: NetworkService(), services: [:],
            keychain: KeychainStore(service: "moe.aletheia.tests.\(UUID())"))

        return DetailsComposer(
            entry: entry,
            registry: registry,
            assets: Compositor.Assets(
                database: client, registry: registry, network: NetworkService()),
            refresher: Compositor.Refresh(database: client, registry: registry),
            trackers: Compositor.Trackers(database: client, authority: authority, services: [:]),
            recommendations: RecommendationsService(options: RecommendationModelOption.all),
            database: client
        )
    }

    static func stored(
        _ id: SeriesRecord.ID,
        registry: Compositor.Registry,
        in db: Database
    ) throws -> DetailsComposer.Stored {
        let series = try #require(try SeriesRecord.fetchOne(db, key: id.rawValue))
        let entry = try #require(
            try RichfulEntryView.filter(RichfulEntryView.Columns.seriesId == id.rawValue).fetchOne(
                db))

        return DetailsComposer.Stored(
            series: series,
            entry: entry,
            chapters: DetailsComposer.Chapters.display(
                try DetailsComposer.Chapters.rows(for: id, in: db), registry: registry),
            origins: try DetailsComposer.origins(for: id, in: db),
            suppliers: try DetailsComposer.suppliers(for: id, in: db),
            covers: try DetailsComposer.covers(for: id, in: db),
            titles: try DetailsComposer.titles(for: id, in: db),
            collections: try DetailsComposer.collections(for: id, in: db),
            trackers: try SeriesTrackerRecord.filter(
                SeriesTrackerRecord.Columns.seriesId == id.rawValue
            )
            .fetchAll(db),
            furthest: try SeriesTrackerRecord.furthest(for: id, in: db),
            duplicates: try DetailsComposer.Identity.definite(for: id, in: db).count,
            history: try DetailsComposer.history(for: id, in: db)
        )
    }
}
