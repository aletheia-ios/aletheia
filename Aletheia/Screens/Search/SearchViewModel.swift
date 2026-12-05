//
//  SearchViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation
import GRDB
import Observation

@MainActor
@Observable
final class SearchViewModel {
    static let limit = 10

    enum SectionPhase: String, Equatable {
        case searching
        case loaded
        case failed
    }

    struct Section: Identifiable {
        let source: Source
        var phase: SectionPhase = .searching
        var stubs: [SeriesStub] = []
        var hasMore = false
        var failure: Failure?

        var id: String { source.descriptor.slug }
        var name: String { source.descriptor.name }
    }

    var query = "" {
        didSet {
            guard query != oldValue else { return }
            scheduleSearch()
        }
    }

    // MARK: Adult sources

    private var searchable: [Source] {
        sources.filter {
            !hiddenSlugs.contains($0.descriptor.slug)
                && !disabledSlugs.contains($0.descriptor.slug)
        }
    }

    @ObservationIgnored private var hiddenSlugs: Set<String> = []

    @ObservationIgnored private var disabledSlugs: Set<String> = []

    private(set) var lockedSources: [String: SourceRecord.ID] = [:]

    private struct Visibility: Equatable {
        var hidden: Set<String> = []
        var disabled: Set<String> = []
        var locked: [String: SourceRecord.ID] = [:]
    }

    var hiddenAdultCount: Int {
        sources.count {
            $0.descriptor.adultOnly && hiddenSlugs.contains($0.descriptor.slug)
        }
    }
    private(set) var active = false
    private(set) var submitted = ""
    private(set) var sections: [Section] = []

    @ObservationIgnored private var sources: [Source] = []
    @ObservationIgnored private var database: DatabaseClient?
    @ObservationIgnored private var correlators: [String: Correlator] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var visibilityTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored var debounce = Timing.debounce
    @ObservationIgnored var recents: RecentSearches? = .titles

    private enum Timing {
        static let debounce: Duration = .milliseconds(400)
    }

    var allEmpty: Bool {
        !sections.isEmpty && sections.allSatisfy { $0.phase == .loaded && $0.stubs.isEmpty }
    }

    var noSources: Bool { active && sections.isEmpty }

    var stateKey: String {
        (active ? "active" : "idle")
            + sections.map { "|\($0.id):\($0.phase.rawValue):\($0.stubs.count)" }.joined()
    }

    func configure(sources: [Source], database: DatabaseClient) {
        guard self.sources.isEmpty else { return }
        self.sources = sources
        self.correlators = Dictionary(
            uniqueKeysWithValues: sources.map {
                ($0.descriptor.slug, Correlator(sourceSlug: $0.descriptor.slug, database: database))
            })

        self.database = database
        observeVisibility()
    }

    func includesAdultSourcesChanged() {
        guard database != nil else { return }
        observeVisibility()
    }

    private func observeVisibility() {
        guard let database else { return }
        let includesAdult = AdultSourceSearch.stored.joinsSearch

        visibilityTask?.cancel()
        visibilityTask = Task { [weak self] in
            guard let self else { return }
            for await visibility in self.observeHiddenSlugs(
                sources: self.sources, database: database, includesAdult: includesAdult)
            {
                guard !Task.isCancelled else { return }
                if visibility.locked != self.lockedSources {
                    self.lockedSources = visibility.locked
                }
                guard
                    visibility.hidden != self.hiddenSlugs
                        || visibility.disabled != self.disabledSlugs
                else { continue }
                self.hiddenSlugs = visibility.hidden
                self.disabledSlugs = visibility.disabled
                guard self.active else { continue }
                self.run(self.submitted)
            }
        }
    }

    private func observeHiddenSlugs(
        sources: [Source], database: DatabaseClient, includesAdult: Bool
    ) -> AsyncStream<Visibility> {
        let bySlug = Dictionary(uniqueKeysWithValues: sources.map { ($0.descriptor.slug, $0) })
        let reader = database.reader

        return AsyncStream { continuation in
            let observation = ValueObservation.tracking { db in
                try SourceRecord.fetchAll(db).reduce(into: Visibility()) { result, record in
                    guard let source = bySlug[record.slug] else { return }

                    if record.disabled { result.disabled.insert(record.slug) }
                    if record.requiresFaceId, let id = record.id { result.locked[record.slug] = id }

                    let adult = source.descriptor.adultOnly
                    if record.hideFromSearch.hides(
                        adultSource: adult, includingAdultSources: includesAdult)
                    {
                        result.hidden.insert(record.slug)
                    }
                }
            }

            let cancellable = observation.start(
                in: reader,
                onError: { _ in continuation.finish() },
                onChange: { continuation.yield($0) }
            )

            continuation.onTermination = { _ in cancellable.cancel() }
        }
    }

    func match(in sectionID: String, for stub: SeriesStub) -> SeriesMatch? {
        correlators[sectionID]?[stub]
    }

    func retry(_ sectionID: String) {
        guard let index = sections.firstIndex(where: { $0.id == sectionID }),
            sections[index].phase == .failed
                || (sections[index].phase == .loaded && sections[index].stubs.isEmpty)
        else { return }

        sections[index].phase = .searching
        sections[index].failure = nil
        let source = sections[index].source
        let text = submitted
        let expected = generation
        Task { [weak self] in
            await self?.searchSection(
                index: index, source: source, text: text, generation: expected)
        }
    }

    func stop() {
        task?.cancel()
        for correlator in correlators.values {
            correlator.stop()
        }
    }

    func resume() {
        for section in sections where section.phase == .loaded {
            correlators[section.id]?.observe(section.stubs, immediate: false)
        }
    }

    private func scheduleSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            task?.cancel()
            generation += 1
            submitted = ""
            active = false
            sections = []
            for correlator in correlators.values {
                correlator.stop()
            }
        } else {
            run(trimmed)
        }
    }

    private func run(_ trimmed: String) {
        task?.cancel()
        generation += 1
        let expected = generation

        task = Task { [weak self, debounce] in
            try? await Task.sleep(for: debounce)
            guard let self, !Task.isCancelled, self.generation == expected else { return }

            let searching = self.searchable
            let failures = AppLog.Failures()
            defer { failures.finish(category: .search) }

            self.submitted = trimmed
            self.recents?.record(trimmed)
            self.active = true
            self.sections = searching.map { Section(source: $0) }

            await withTaskGroup(of: Void.self) { group in
                for (index, source) in searching.enumerated() {
                    group.addTask { @MainActor [weak self] in
                        await self?.searchSection(
                            index: index,
                            source: source,
                            text: trimmed,
                            generation: expected,
                            failures: failures
                        )
                    }
                }
            }
        }
    }

    private func searchSection(
        index: Int, source: Source, text: String, generation expected: Int,
        failures: AppLog.Failures = AppLog.Failures()
    )
        async
    {
        let query = SearchQuery(text: text, filters: [], sort: nil, cursor: nil)
        do {
            #if DEBUG
                try await DemoMode.park("search-sections")
            #endif

            let page = try await source.search(query)
            guard generation == expected, sections.indices.contains(index) else { return }

            let stubs = Array(page.items.prefix(Self.limit))
            sections[index].stubs = stubs
            sections[index].hasMore = page.next != nil || page.items.count > Self.limit
            sections[index].phase = .loaded
            correlators[source.descriptor.slug]?.observe(stubs)
        } catch is CancellationError {
        } catch let error as URLError where error.code == .cancelled {
        } catch {
            guard generation == expected, sections.indices.contains(index) else { return }
            guard !Failure.isCancellation(error) else { return }
            sections[index].failure = Failure(error, fallback: "Couldn't Search")
            sections[index].phase = .failed
            failures.record(
                "global search failed for '\(source.descriptor.slug)' - \(error)", level: .error,
                category: .search)
        }
    }
}
