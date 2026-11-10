//
//  DetailsComposer.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/8/2026.
//

import Foundation
import Observation
import Tagged

@MainActor
protocol DetailsApplying {
    func apply(_ stored: DetailsComposer.Stored)
}

@MainActor
protocol DetailsWriting {
    var saving: Bool { get }
    var failure: Failure? { get }

    func clear()
}

@MainActor
@Observable
final class DetailsComposer {
    let series: Series
    let library: Library
    let chapters: Chapters
    let sources: Sources
    let tracking: Tracking
    let identity: Identity
    let refresh: Refresh
    let recommendations: Recommendations
    let cadence: Cadence

    let entry: SeriesEntry

    let registry: Compositor.Registry
    let assets: Compositor.Assets
    let refresher: Compositor.Refresh
    let database: DatabaseClient

    var seriesId: SeriesRecord.ID?

    var failure: Failure?

    var resetFailure: Failure?

    @ObservationIgnored nonisolated(unsafe) var stream: Task<Void, Never>?

    var held: SeriesRecord.ID?

    var applied = false

    var started = false

    init(
        entry: SeriesEntry,
        registry: Compositor.Registry,
        assets: Compositor.Assets,
        refresher: Compositor.Refresh,
        trackers: Compositor.Trackers,
        recommendations: RecommendationsService,
        database: DatabaseClient
    ) {
        self.entry = entry
        self.registry = registry
        self.assets = assets
        self.refresher = refresher
        self.database = database

        series = Series(
            registry: registry,
            assets: assets,
            database: database,
            stub: Self.stub(in: entry),
            source: Self.opener(in: entry, registry: registry)
        )
        library = Library(database: database)
        chapters = Chapters(database: database)
        sources = Sources(registry: registry, database: database)
        tracking = Tracking(host: trackers, database: database)
        identity = Identity(registry: registry, assets: assets, database: database)
        refresh = Refresh(
            entry: entry,
            refresher: refresher,
            registry: registry,
            trackers: trackers
        )
        self.recommendations = Recommendations(
            service: recommendations, assets: assets, database: database)
        cadence = Cadence()
    }

    var ready: Bool { applied && !identity.isAmbiguous }

    var actionFailure: Failure? { resetFailure ?? series.failure ?? identity.failure }

    func dismissActionFailure() {
        resetFailure = nil
        series.clear()
        identity.clear()
    }

    var opener: Source? { Self.opener(in: entry, registry: registry) }

    nonisolated static func opener(
        in entry: SeriesEntry,
        registry: Compositor.Registry
    ) -> Source? {
        guard case .source(let slug, _) = entry else { return nil }
        return registry.source(slug: slug)
    }

    var stub: SeriesStub? { Self.stub(in: entry) }

    nonisolated static func stub(in entry: SeriesEntry) -> SeriesStub? {
        guard case .source(_, let stub) = entry else { return nil }
        return stub
    }

    func load() async {
        guard !started else { return }
        started = true

        switch entry {
        case .library(let id):
            observe(id)

        case .source:
            await resolve()
        }
    }

    func retry() async {
        failure = nil
        started = false
        await load()
    }

    func cancel() {
        identity.dismiss()
        stream?.cancel()
        stream = nil
    }

    deinit {
        stream?.cancel()
    }
}
