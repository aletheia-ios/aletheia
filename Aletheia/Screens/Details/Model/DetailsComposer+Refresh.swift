//
//  DetailsComposer+Refresh.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/8/2026.
//

import Foundation
import Observation
import Tagged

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

        private(set) var metadataState: MetadataState = .idle
        private(set) var trackerLinks: [SeriesTrackerRecord] = []
        private var metadataDismissal: Task<Void, Never>?

        @ObservationIgnored private var primed = false

        @ObservationIgnored private var adopted = false

        @ObservationIgnored private var checkedDate: Date = .distantPast
        @ObservationIgnored private var seriesId: SeriesRecord.ID?

        private let entry: SeriesEntry
        private let refresher: Compositor.Refresh
        private let registry: Compositor.Registry
        private let trackers: Compositor.Trackers

        init(
            entry: SeriesEntry,
            refresher: Compositor.Refresh,
            registry: Compositor.Registry,
            trackers: Compositor.Trackers
        ) {
            self.entry = entry
            self.refresher = refresher
            self.registry = registry
            self.trackers = trackers
        }

        func apply(_ stored: Stored) {
            seriesId = stored.series.id

            let names = stored.origins.map { $0.sourceName ?? $0.sourceSlug ?? "" }

            let mapped = stored.origins.compactMap { row -> Origin? in
                guard row.installed, !row.disconnected, !row.disabled else { return nil }
                guard let slug = row.sourceSlug, let source = registry.source(slug: slug) else {
                    return nil
                }

                let name = row.sourceName ?? slug
                let marker = OriginMarker.make(slug: row.slug, name: name, among: names)

                return Origin(
                    id: row.id,
                    slug: row.slug,
                    sourceSlug: slug,
                    name: OriginMarker.label(name, marker: marker),
                    icon: source.descriptor.icon
                )
            }

            if origins != mapped { origins = mapped }
            trackerLinks = stored.trackers

            checkedDate =
                mapped.first
                .flatMap { first in stored.origins.first { $0.id == first.id } }
                .map(\.chaptersFetchedDate)
                ?? stored.origins.first?.chaptersFetchedDate
                ?? .distantPast
        }

        var isRunning: Bool {
            if case .running = state { true } else { false }
        }

        var canStart: Bool { !origins.isEmpty && !isRunning }

        var isMetadataRunning: Bool {
            if case .running = metadataState { true } else { false }
        }

        var canRefreshMetadata: Bool {
            (!origins.isEmpty || !trackerLinks.isEmpty) && !isMetadataRunning
        }

        @discardableResult
        func walk(metadata: Bool) async -> Bool {
            guard canStart else { return false }
            let failureLog = AppLog.Failures()
            defer { failureLog.finish(category: .refresh) }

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
                            _ = await refresher.metadata(
                                source: source,
                                seriesSlug: target.slug,
                                originId: originId,
                                failureLog: failureLog
                            )
                        }

                        return (
                            target.id,
                            await refresher.chapters(
                                source: source,
                                seriesSlug: target.slug,
                                originId: originId,
                                failureLog: failureLog
                            )
                        )
                    }
                }

                for await (originId, result) in group {
                    guard let index = outcomes.firstIndex(where: { $0.id == originId }) else {
                        continue
                    }
                    outcomes[index].result = result
                    state = .running(outcomes)
                }
            }

            state = .finished(outcomes)

            #if DEBUG
                if !DemoMode.holds("details-refresh-pill") { schedule() }
            #else
                schedule()
            #endif

            return outcomes.contains { if case .added = $0.result { true } else { false } }
        }

        func refreshMetadata() async {
            guard canRefreshMetadata else { return }
            let failureLog = AppLog.Failures()
            defer { failureLog.finish(category: .metadata) }

            metadataDismissal?.cancel()

            var rows: [MetadataOutcomeRow] =
                origins.map { MetadataOutcomeRow(id: .origin($0.id), name: $0.name) }
                + trackerLinks.map {
                    MetadataOutcomeRow(id: .tracker($0.tracker), name: $0.tracker.name)
                }
            metadataState = .running(rows)

            let targets = origins
            let links = trackerLinks

            await withTaskGroup(of: (MetadataTarget, MetadataOutcome).self) { group in
                for target in targets {
                    guard let source = registry.source(slug: target.sourceSlug) else { continue }
                    let originId = OriginRecord.ID(rawValue: target.id)

                    group.addTask { [refresher] in
                        (
                            .origin(target.id),
                            await refresher.metadata(
                                source: source, seriesSlug: target.slug, originId: originId,
                                failureLog: failureLog)
                        )
                    }
                }

                for link in links {
                    group.addTask { [trackers] in
                        (
                            .tracker(link.tracker),
                            await trackers.refreshMetadata(link, failureLog: failureLog)
                        )
                    }
                }

                for await (target, result) in group {
                    guard let index = rows.firstIndex(where: { $0.id == target }) else { continue }
                    rows[index].result = result
                    metadataState = .running(rows)
                }
            }

            metadataState = .finished(rows)

            #if DEBUG
                if !DemoMode.holds("details-refresh-pill") { scheduleMetadataDismissal() }
            #else
                scheduleMetadataDismissal()
            #endif
        }

        private func scheduleMetadataDismissal() {
            metadataDismissal?.cancel()
            metadataDismissal = Task { [weak self] in
                try? await Task.sleep(for: Self.linger)
                guard !Task.isCancelled else { return }
                self?.metadataState = .idle
            }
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
            guard checkedDate < Date.now.addingTimeInterval(-Constants.Refresh.staleAfter) else {
                return
            }
            guard !origins.isEmpty else { return }

            let targets = origins
            primed = true
            fetching = true

            Task { [weak self, refresher, registry] in
                await withTaskGroup(of: Void.self) { group in
                    for target in targets {
                        guard let source = registry.source(slug: target.sourceSlug) else {
                            continue
                        }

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

    func refreshMetadata() async {
        await refresh.refreshMetadata()
        if let seriesId { assets.enqueue(series: seriesId) }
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

    enum MetadataTarget: Hashable, Sendable {
        case origin(Int64)
        case tracker(Tracker)
    }

    struct MetadataOutcomeRow: Identifiable, Equatable {
        let id: MetadataTarget
        let name: String
        var result: MetadataOutcome?
    }

    enum MetadataState: Equatable {
        case idle
        case running([MetadataOutcomeRow])
        case finished([MetadataOutcomeRow])

        var outcomes: [MetadataOutcomeRow] {
            switch self {
            case .idle: []
            case .running(let outcomes), .finished(let outcomes): outcomes
            }
        }
    }

    struct Origin: Sendable, Identifiable, Hashable {
        let id: Int64
        let slug: String
        let sourceSlug: String
        let name: String
        let icon: URL?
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
        let icon: URL?
        var result: OriginRefresher.Outcome?
    }
}
