//
//  DetailsComposer+Recommendations.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation
import Observation
import Tagged

extension DetailsComposer {
    @MainActor
    @Observable
    final class Recommendations: DetailsApplying {
        private(set) var phase: LoadPhase = .pending
        private(set) var results: [Recommendation] = []

        private(set) var seed: Seed?

        private(set) var context: ImpressionContext?

        @ObservationIgnored private var payload: Payload?
        @ObservationIgnored private var running: Task<Void, Never>?
        @ObservationIgnored private let recommender: Recommender
        @ObservationIgnored private let impressions: Compositor.Impressions
        @ObservationIgnored private var seriesId: SeriesRecord.ID?

        init(recommender: Recommender, impressions: Compositor.Impressions) {
            self.recommender = recommender
            self.impressions = impressions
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
            running = Task { [recommender, impressions, seriesId] in
                do {
                    let set = try await recommender.recommend(
                        payload,
                        ceiling: Self.ceiling,
                        formats: CatalogFormat.comics,
                        limit: Self.limit)
                    guard !Task.isCancelled else { return }

                    var next: ImpressionContext?
                    if let seriesId {
                        let descriptor = await recommender.descriptor
                        let owned = await impressions.owned()
                        guard !Task.isCancelled else { return }
                        next = ImpressionContext(
                            batchId: Compositor.Impressions.batch(),
                            series: seriesId,
                            seedCatalogId: set.seedCatalogId,
                            modelVersion: "\(descriptor.slug)/format\(descriptor.formatVersion)",
                            owned: owned)
                        impressions.stamp(catalogId: set.seedCatalogId, for: seriesId)
                    }

                    seed = set.seed
                    context = next
                    results = set.results
                    phase = set.results.isEmpty ? .empty : .content
                } catch {
                    guard !Task.isCancelled else { return }
                    results = []
                    phase = .empty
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
