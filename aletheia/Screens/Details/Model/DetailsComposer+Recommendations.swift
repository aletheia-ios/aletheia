//
//  DetailsComposer+Recommendations.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation
import Observation
import Tagged

enum RecommendationsPhase: Hashable {
    case pending
    case content
    case empty
    case noModel
    case failed
}

extension DetailsComposer {
    @MainActor
    @Observable
    final class Recommendations: DetailsApplying {
        private(set) var phase: RecommendationsPhase = .pending
        private(set) var results: [Recommendation] = []

        private(set) var seed: Seed?

        private(set) var context: ImpressionContext?

        @ObservationIgnored private var payload: Payload?
        @ObservationIgnored private var running: Task<Void, Never>?
        @ObservationIgnored private let recommender: Recommender
        @ObservationIgnored private let impressions: Compositor.Impressions
        @ObservationIgnored private let recommendationsCache: Compositor.Recommendations
        @ObservationIgnored private var seriesId: SeriesRecord.ID?

        init(
            recommender: Recommender,
            impressions: Compositor.Impressions,
            recommendationsCache: Compositor.Recommendations
        ) {
            self.recommender = recommender
            self.impressions = impressions
            self.recommendationsCache = recommendationsCache
        }

        struct ImpressionContext: Equatable {
            let batchId: String
            let series: SeriesRecord.ID
            let seedCatalogId: CatalogID?
            let modelVersion: String
            let owned: Set<CatalogID>
        }

        func apply(_ stored: Stored) {
            seriesId = SeriesRecord.ID(rawValue: stored.entry.seriesId)

            var next = Payload(
                titles: stored.titles.map(\.value),
                tags: Series.split(stored.entry.tags)
            )
            if let linked = stored.trackers.first(where: { $0.tracker == .mangaBaka }) {
                next.catalogId = CatalogID(rawValue: Int32(linked.remoteId))
            }

            guard next != payload else { return }
            payload = next
            load(next)
        }

        private func load(_ payload: Payload) {
            running?.cancel()
            phase = .pending
            running = Task { [recommender, impressions, recommendationsCache, seriesId] in
                guard let seriesId else { return }
                let descriptor = await recommender.descriptor

                if let cached = await recommendationsCache.fetch(
                    seriesId: seriesId, packId: descriptor.slug),
                    cached.fingerprint == payload.fingerprint,
                    let decoded = try? JSONDecoder().decode(
                        [Recommendation].self, from: cached.rail)
                {
                    guard !Task.isCancelled else { return }
                    results = decoded
                    phase = decoded.isEmpty ? .empty : .content
                    return
                }

                do {
                    let set = try await recommender.recommend(
                        payload,
                        ceiling: Self.ceiling,
                        formats: CatalogFormat.comics,
                        limit: Self.limit)
                    guard !Task.isCancelled else { return }

                    let owned = await impressions.owned()
                    guard !Task.isCancelled else { return }
                    let next = ImpressionContext(
                        batchId: Compositor.Impressions.batch(),
                        series: seriesId,
                        seedCatalogId: set.seedCatalogId,
                        modelVersion: "\(descriptor.slug)/format\(descriptor.formatVersion)",
                        owned: owned)

                    seed = set.seed
                    context = next
                    results = set.results
                    phase = set.results.isEmpty ? .empty : .content

                    if let encoded = try? JSONEncoder().encode(set.results) {
                        await recommendationsCache.save(
                            seriesId: seriesId,
                            packId: descriptor.slug,
                            catalogId: set.seedCatalogId.map { Int64($0.rawValue) },
                            fingerprint: payload.fingerprint,
                            rail: encoded)
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    results = []
                    if case RecommenderError.unavailable = error {
                        phase = .noModel
                    } else {
                        phase = .failed
                    }
                    AppLog.shared.log(
                        "recommendations unavailable - \(error)",
                        category: "recommender")
                }
            }
        }

        static let ceiling: ContentCeiling = .suggestive
        static let limit = 20
    }
}
