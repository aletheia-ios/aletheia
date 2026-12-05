//
//  DetailsComposer+Recommendations.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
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
        static let ceiling: Int32 = 1
        static let limit = 20

        private(set) var phase: RecommendationsPhase = .pending
        private(set) var results: [Recommendation] = []
        private(set) var themed: [ThemedRail] = []
        private(set) var owned: Set<Int32> = []

        @ObservationIgnored private var seed: V3Seed?
        @ObservationIgnored private var seriesId: Int64?
        @ObservationIgnored private var running: Task<Void, Never>?
        @ObservationIgnored private let service: RecommendationsService
        @ObservationIgnored private let assets: Compositor.Assets
        @ObservationIgnored private let database: DatabaseClient

        init(service: RecommendationsService, assets: Compositor.Assets, database: DatabaseClient) {
            self.service = service
            self.assets = assets
            self.database = database
        }

        func apply(_ stored: Stored) {
            let next = Self.seed(from: stored, cover: assets.local(for: stored.entry.path))
            guard next != seed else { return }
            seed = next
            seriesId = stored.series.id?.rawValue
            load(next, series: seriesId)
        }

        func retry() {
            guard let seed else { return }
            load(seed, series: seriesId)
        }

        nonisolated static func seed(from stored: Stored, cover: URL?) -> V3Seed {
            let titles = [stored.entry.title] + stored.titles.map(\.value)
            let tags = Series.split(stored.entry.tags)
            let earliest = stored.chapters.map(\.publishedDate)
                .filter { $0.timeIntervalSince1970 > 0 }.min()

            return V3Seed(
                titles: titles,
                tags: tags,
                creators: Series.split(stored.entry.authors),
                synopsis: stored.entry.synopsis ?? "",
                type: .guess(tags: tags, titles: titles),
                classification: stored.entry.classification ?? .Unknown,
                publication: stored.entry.publication ?? .Unknown,
                year: earliest.map { Calendar(identifier: .gregorian).component(.year, from: $0) },
                chapters: stored.chapters.map(\.number).max().map { Int($0.rounded()) },
                cover: cover)
        }

        private func load(_ seed: V3Seed, series: Int64?) {
            running?.cancel()
            running = Task { [service, database] in
                guard await service.isAvailable else {
                    results = []
                    themed = []
                    phase = .noModel
                    return
                }
                if results.isEmpty { phase = .pending }

                do {
                    #if DEBUG
                        try await DemoMode.park("details-recs")
                        try DemoMode.fault("details-recs")
                    #endif

                    let library =
                        await service.readsLibrary
                        ? try await LibrarySeries.read(from: database, reads: false)
                        : []
                    var next = try await service.similar(
                        seed, ceiling: Self.ceiling, limit: Self.limit, library: library)

                    #if DEBUG
                        if DemoMode.holds("details-recs-empty") {
                            next = SimilarTitles(main: [], themed: [])
                        }
                    #endif

                    let mine = library.isEmpty ? [] : (try? await service.owned(library)) ?? []

                    guard !Task.isCancelled else { return }
                    results = next.main
                    themed = next.themed
                    owned = mine
                    phase = next.main.isEmpty ? .empty : .content
                } catch {
                    guard !Task.isCancelled, !Failure.isCancellation(error) else { return }
                    AppLog.shared.log(
                        "series \(series.map { "\($0)" } ?? "unsaved") recommendations failed - \(error)",
                        level: .error, category: .recommendations)
                    phase = .failed
                }
            }
        }
    }
}
