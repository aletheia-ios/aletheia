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

        @ObservationIgnored private var payload: Payload?
        @ObservationIgnored private var running: Task<Void, Never>?
        @ObservationIgnored private let recommender: Recommender

        init(recommender: Recommender) {
            self.recommender = recommender
        }

        func apply(_ stored: Stored) {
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
            running = Task { [recommender] in
                do {
                    let set = try await recommender.recommend(
                        payload,
                        ceiling: Self.ceiling,
                        formats: CatalogFormat.comics,
                        limit: Self.limit)
                    guard !Task.isCancelled else { return }
                    seed = set.seed
                    results = set.results
                    phase = set.results.isEmpty ? .empty : .content
                } catch {
                    guard !Task.isCancelled else { return }
                    results = []
                    phase = .empty
                    AppLog.shared.log("recommendations unavailable - \(error)",
                                      category: "recommender")
                }
            }
        }

        static let ceiling: ContentCeiling = .suggestive
        static let limit = 20
    }
}
