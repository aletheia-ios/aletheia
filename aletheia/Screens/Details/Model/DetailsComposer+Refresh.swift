//
//  DetailsComposer+Refresh.swift
//  aletheia
//
//  Created by Angelo Carasig on 12/8/2026.
//

import Foundation
import Tagged
import Observation
import struct SwiftUI.ImageResource

extension DetailsComposer {
    @MainActor
    @Observable
    final class Refresh: DetailsApplying {
        private(set) var state: State = .idle

        private(set) var origins: [Origin] = []

        private(set) var retrying: Set<Int64> = []
        private(set) var fetching = false

        var dismissal: Task<Void, Never>?

        @ObservationIgnored private var primed = false

        @ObservationIgnored private var adopted = false

        @ObservationIgnored private var checkedDate: Date = .distantPast
        @ObservationIgnored private var seriesId: SeriesRecord.ID?

        private let entry: SeriesEntry
        private let refresher: Compositor.Refresh
        private let registry: Compositor.Registry

        init(
            entry: SeriesEntry,
            refresher: Compositor.Refresh,
            registry: Compositor.Registry
        ) {
            self.entry = entry
            self.refresher = refresher
            self.registry = registry
        }

        func apply(_ stored: Stored) {
            seriesId = stored.series.id

            let mapped = stored.origins.compactMap { row -> Origin? in
                guard row.installed, !row.disconnected, !row.disabled else { return nil }
                guard let slug = row.sourceSlug, let source = registry.source(slug: slug) else { return nil }

                return Origin(
                    id: row.id,
                    slug: row.slug,
                    sourceSlug: slug,
                    name: row.sourceName ?? slug,
                    icon: source.descriptor.icon
                )
            }

            if origins != mapped { origins = mapped }

            checkedDate = mapped.first
                .flatMap { first in stored.origins.first { $0.id == first.id } }
                .map(\.chaptersFetchedDate)
                ?? stored.origins.first?.chaptersFetchedDate
                ?? .distantPast
        }

        var isRunning: Bool {
            if case .running = state { true } else { false }
        }

        var canStart: Bool { !origins.isEmpty && !isRunning }

        @discardableResult
        func walk(metadata: Bool) async -> Bool {
            guard canStart else { return false }

            let targets = origins
            dismissal?.cancel()
            fetching = true
            defer { fetching = false }

            if let seriesId { refresher.dequeue(series: seriesId.rawValue) }

            var outcomes = targets.map {
                Outcome(id: $0.id, name: $0.name, icon: $0.icon)
            }
            state = .running(outcomes)

            await withTaskGroup(of: (Int64, OriginRefresher.Outcome).self) { group in
                for target in targets {
                    guard let source = registry.source(slug: target.sourceSlug) else { continue }
                    let originId = OriginRecord.ID(rawValue: target.id)

                    group.addTask { [refresher] in
                        if metadata {
                            await refresher.metadata(
                                source: source,
                                seriesSlug: target.slug,
                                originId: originId
                            )
                        }

                        return (
                            target.id,
                            await refresher.chapters(
                                source: source,
                                seriesSlug: target.slug,
                                originId: originId
                            )
                        )
                    }
                }

                for await (originId, result) in group {
                    guard let index = outcomes.firstIndex(where: { $0.id == originId }) else { continue }
                    outcomes[index].result = result
                    state = .running(outcomes)
                }
            }

            state = .finished(outcomes)
            schedule()

            return outcomes.contains { if case .added = $0.result { true } else { false } }
        }

        func retry(_ originId: Int64) async {
            guard !retrying.contains(originId) else { return }
            guard let target = origins.first(where: { $0.id == originId }) else { return }
            guard let source = registry.source(slug: target.sourceSlug) else { return }

            retrying.insert(originId)
            defer { retrying.remove(originId) }

            _ = await refresher.chapters(
                source: source,
                seriesSlug: target.slug,
                originId: OriginRecord.ID(rawValue: originId)
            )
        }

        func prime() {
            guard !primed, !fetching else { return }
            guard case .source = entry else { return }
            guard checkedDate < Date.now.addingTimeInterval(-Constants.Refresh.staleAfter) else { return }
            guard !origins.isEmpty else { return }

            let targets = origins
            primed = true
            fetching = true

            Task { [weak self, refresher, registry] in
                await withTaskGroup(of: Void.self) { group in
                    for target in targets {
                        guard let source = registry.source(slug: target.sourceSlug) else { continue }

                        group.addTask {
                            _ = await refresher.chapters(
                                source: source,
                                seriesSlug: target.slug,
                                originId: OriginRecord.ID(rawValue: target.id)
                            )
                        }
                    }
                }

                self?.fetching = false
            }
        }

        func adopt() {
            guard !adopted, !isRunning else { return }

            let live = origins.filter { refresher.isChecking(origin: $0.id) }
            guard !live.isEmpty else { return }

            adopted = true
            Task { [weak self] in await self?.join(live) }
        }

        func join(_ live: [Origin]) async {
            var outcomes = live.map {
                Outcome(id: $0.id, name: $0.name, icon: $0.icon)
            }
            state = .running(outcomes)

            await withTaskGroup(of: (Int64, OriginRefresher.Outcome?).self) { group in
                for target in live {
                    let originId = OriginRecord.ID(rawValue: target.id)

                    group.addTask { [refresher] in
                        (target.id, await refresher.join(originId: originId))
                    }
                }

                for await (originId, outcome) in group {
                    guard
                        let outcome,
                        let index = outcomes.firstIndex(where: { $0.id == originId })
                    else { continue }

                    outcomes[index].result = outcome
                    state = .running(outcomes)
                }
            }

            state = .finished(outcomes)
            schedule()
        }

        func schedule() {
            dismissal?.cancel()
            dismissal = Task { [weak self] in
                try? await Task.sleep(for: Self.linger)
                guard !Task.isCancelled else { return }
                self?.state = .idle
            }
        }

        func began(_ origin: Origin) {
            state = .running([Outcome(id: origin.id, name: origin.name, icon: origin.icon)])
        }

        func ended(_ origin: Origin, _ result: OriginRefresher.Outcome?) {
            state = .finished([
                Outcome(id: origin.id, name: origin.name, icon: origin.icon, result: result)
            ])
            schedule()
        }
    }
}

extension DetailsComposer {
    func refresh() async {
        await run(metadata: true)
    }

    func refreshChapters() async {
        await run(metadata: false)
    }

    private func run(metadata: Bool) async {
        let added = await refresh.walk(metadata: metadata)

        if metadata, let seriesId { assets.enqueue(series: seriesId) }

        guard added else { return }

        await sources.languages()
        await sources.scanlators()
    }
}

extension DetailsComposer.Refresh {
    static let linger: Duration = .seconds(3)

    struct Origin: Sendable, Identifiable, Hashable {
        let id: Int64
        let slug: String
        let sourceSlug: String
        let name: String
        let icon: ImageResource?
    }

    enum State: Equatable {
        case idle
        case running([Outcome])
        case finished([Outcome])

        var outcomes: [Outcome] {
            switch self {
            case .idle: []
            case .running(let outcomes), .finished(let outcomes): outcomes
            }
        }
    }

    struct Outcome: Identifiable, Equatable {
        let id: Int64
        let name: String
        let icon: ImageResource?
        var result: OriginRefresher.Outcome?
    }
}
