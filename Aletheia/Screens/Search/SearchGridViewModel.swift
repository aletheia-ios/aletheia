//
//  SearchGridViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation
import Observation

import struct SwiftUI.ImageResource

struct GridEntry: Identifiable, Equatable, Sendable {
    let stub: SeriesStub
    let page: Int

    var id: String { "\(stub.slug)#\(page)" }
}

@MainActor
@Observable
final class SearchGridViewModel {
    let source: Source
    private let preset: SourcePreset?
    private let correlator: Correlator

    private(set) var entries: [GridEntry] = []
    private(set) var prefetchIDs: Set<GridEntry.ID> = []
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var hasMore = true
    var failure: Failure?

    var searchText: String { didSet { if searchText != oldValue { revealed = false } } }
    var filters: [FilterSelection] { didSet { if filters != oldValue { revealed = false } } }
    var sort: SortSelection? { didSet { if sort != oldValue { revealed = false } } }

    var revealed = false

    private var cursor: String?
    private var batch = 1
    @ObservationIgnored var debounce: @MainActor @Sendable () async -> Void = {
        try? await Task.sleep(for: .milliseconds(300))
    }
    private let prefetchDistance = 10

    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var observationTask: Task<Void, Never>?
    @ObservationIgnored private var pendingChange: Task<Void, Never>?
    @ObservationIgnored private var searched: SearchState?

    var title: String { preset?.name ?? "Search" }
    var isAdultSource: Bool { source.descriptor.adultOnly }
    var sourceName: String { source.descriptor.name }
    var sourceIcon: URL? { source.descriptor.icon }
    var sourceDescription: String { source.descriptor.description }

    // MARK: Adult content

    private(set) var gateOpen = false

    var blursAdult: Bool { gateOpen && !revealed }

    func obscures(_ stub: SeriesStub) -> Bool { blursAdult && stub.adult }

    private var filtersLoaded: [SourceFilter]?
    var supportedFilters: [SourceFilter] { filtersLoaded ?? source.descriptor.filters.loaded ?? [] }
    var supportedSort: SourceFilter.Sort { source.descriptor.supportedSort }
    var sortOptions: [SourceFilter.Option] { supportedSort.options }
    var supportsRefine: Bool { !supportedFilters.isEmpty && route == nil }

    var route: String? { preset?.route }

    var supportsSort: Bool { preset == nil }

    var supportsSearch: Bool { route == nil }

    var selectedSortID: String? { sort?.optionID }

    var selectedSortName: String {
        let id = sort?.optionID ?? supportedSort.defaultSort
        return sortOptions.first { $0.id == id }?.name ?? "Sort"
    }

    var defaultSortName: String {
        let id = supportedSort.defaultSort
        guard let name = sortOptions.first(where: { $0.id == id })?.name else { return "Automatic" }
        return "Automatic (\(name))"
    }

    var activeFilterCount: Int {
        filters.reduce(0) { total, selection in
            switch selection {
            case .text(_, let value): return total + (value.isEmpty ? 0 : 1)
            case .number: return total + 1
            case .select: return total + 1
            case .multiSelect(_, let included, let excluded):
                return total + included.count + excluded.count
            }
        }
    }

    var isIdle: Bool {
        guard preset == nil else { return false }
        return searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && filters.isEmpty
            && sort == nil
    }

    // MARK: Applied filters

    struct Applied: Identifiable, Hashable, Sendable {
        let filterID: String
        let optionID: String
        let name: String
        let excluded: Bool

        var id: String { "\(filterID)\u{1F}\(optionID)" }
    }

    var applied: [Applied] {
        filters.flatMap { selection -> [Applied] in
            switch selection {
            case .multiSelect(let id, let included, let excluded):
                return included.map {
                    Applied(filterID: id, optionID: $0, name: label(id, $0), excluded: false)
                }
                    + excluded.map {
                        Applied(filterID: id, optionID: $0, name: label(id, $0), excluded: true)
                    }

            case .select(let id, let optionID):
                return [
                    Applied(
                        filterID: id, optionID: optionID, name: label(id, optionID), excluded: false
                    )
                ]

            case .number(let id, let value):
                return [
                    Applied(
                        filterID: id, optionID: String(value), name: "\(name(of: id)) \(value)",
                        excluded: false)
                ]

            case .text(let id, let value):
                guard !value.isEmpty else { return [] }
                return [Applied(filterID: id, optionID: value, name: value, excluded: false)]
            }
        }
    }

    func remove(_ chip: Applied) {
        guard let index = filters.firstIndex(where: { $0.id == chip.filterID }) else { return }
        defer { refreshGate() }

        switch filters[index] {
        case .multiSelect(let id, let included, let excluded):
            let remainingIncluded = included.filter { $0 != chip.optionID }
            let remainingExcluded = excluded.filter { $0 != chip.optionID }
            if remainingIncluded.isEmpty, remainingExcluded.isEmpty {
                filters.remove(at: index)
            } else {
                filters[index] = .multiSelect(
                    id: id, included: remainingIncluded, excluded: remainingExcluded)
            }

        case .select, .number, .text:
            filters.remove(at: index)
        }
    }

    private func label(_ filterID: String, _ optionID: String) -> String {
        for filter in supportedFilters {
            switch filter {
            case .select(let id, _, let options) where id == filterID:
                return options.first { $0.id == optionID }?.name ?? optionID
            case .multiSelect(let id, _, let options, _) where id == filterID:
                return options.first { $0.id == optionID }?.name ?? optionID
            default:
                continue
            }
        }
        return optionID
    }

    private func name(of filterID: String) -> String {
        for filter in supportedFilters {
            switch filter {
            case .text(let id, let name), .number(let id, let name),
                .select(let id, let name, _), .multiSelect(let id, let name, _, _):
                if id == filterID { return name }
            }
        }
        return filterID
    }

    func selectSort(_ optionID: String?) {
        guard let optionID else {
            sort = nil
            return
        }
        sort = SortSelection(optionID: optionID)
    }

    var isDefaultSort: Bool { sort == nil }

    func selection(for id: String) -> FilterSelection? {
        filters.first { $0.id == id }
    }

    func setSelection(_ selection: FilterSelection?, for id: String) {
        filters.removeAll { $0.id == id }
        if let selection { filters.append(selection) }
        refreshGate()
    }

    func clearFilters() {
        filters.removeAll()
        sort = nil
        refreshGate()
    }

    init(source: Source, preset: SourcePreset, database: DatabaseClient) {
        self.source = source
        self.preset = preset
        self.correlator = Correlator(sourceSlug: source.descriptor.slug, database: database)
        self.searchText = ""
        self.filters = preset.filters
        self.sort = preset.sort
        refreshGate()
    }

    init(source: Source, query: String, database: DatabaseClient) {
        self.source = source
        self.preset = nil
        self.correlator = Correlator(sourceSlug: source.descriptor.slug, database: database)
        self.searchText = query
        self.filters = []
        self.sort = nil
        refreshGate()
    }

    init(source: Source, database: DatabaseClient) {
        self.source = source
        self.preset = nil
        self.correlator = Correlator(sourceSlug: source.descriptor.slug, database: database)
        self.searchText = ""
        self.filters = []
        self.sort = nil
        refreshGate()
    }

    func loadFilters() async {
        filtersLoaded = await source.descriptor.filters.prepared()
    }

    private func refreshGate() {
        gateOpen = source.allowsAdult(
            for: SearchQuery(text: nil, filters: filters, sort: nil, cursor: nil))
    }

    func match(for stub: SeriesStub) -> SeriesMatch? {
        correlator[stub]
    }

    func startObserving() {
        observationTask?.cancel()
        pendingChange?.cancel()
        correlator.observe(entries.map(\.stub))
        searched = state
        observationTask = Task { @MainActor in
            if entries.isEmpty, !isIdle { triggerSearch() }

            for await _ in Observations({ self.state }) {
                pendingChange?.cancel()
                pendingChange = Task { @MainActor [debounce] in
                    await debounce()
                    guard !Task.isCancelled, state != searched else { return }
                    searched = state

                    guard !isIdle else {
                        searchTask?.cancel()
                        resetPagination()
                        return
                    }

                    resetPagination()
                    triggerSearch()
                }
            }
        }
    }

    func stopObserving() {
        observationTask?.cancel()
        pendingChange?.cancel()
        searchTask?.cancel()
        observationTask = nil
        pendingChange = nil
        searchTask = nil
        correlator.stop()
    }

    func loadMore() {
        guard !isLoading, !isLoadingMore, hasMore, failure == nil, cursor != nil else { return }
        triggerSearch(loadingMore: true)
    }

    func retry() {
        resetPagination()
        triggerSearch()
    }

    private var state: SearchState {
        SearchState(text: searchText, filters: filters, sort: sort)
    }

    private func triggerSearch(loadingMore: Bool = false) {
        searchTask?.cancel()
        searchTask = Task { @MainActor in
            await performSearch(loadingMore: loadingMore)
        }
    }

    private func performSearch(loadingMore: Bool) async {
        if loadingMore { isLoadingMore = true } else { isLoading = true }

        let slug = source.descriptor.slug
        let requested = loadingMore ? batch + 1 : 1
        let startedAt = ContinuousClock.now
        AppLog.shared.log(
            "page \(requested) requested for '\(slug)' - \(entries.count) entries loaded",
            category: .search)

        do {
            try Task.checkCancellation()

            #if DEBUG
                try await DemoMode.park(loadingMore ? "search-more" : "search-source")
            #endif

            let query = SearchQuery(
                text: searchText.isEmpty ? nil : searchText,
                filters: filters,
                sort: sort,
                cursor: loadingMore ? cursor : nil,
                route: route
            )
            let result = try await source.search(query)

            try Task.checkCancellation()

            let fetched = result.items.map { GridEntry(stub: $0, page: requested) }
            let shown = loadingMore ? Set(entries.map(\.stub.slug)) : []
            let inPage = fetched.count - Set(fetched.map(\.stub.slug)).count
            let repeated = fetched.count { shown.contains($0.stub.slug) }
            AppLog.shared.log(
                "page \(requested) landed for '\(slug)' - \(fetched.count) series, \(inPage) repeated in page, \(repeated) already shown, more \(result.next != nil), \((ContinuousClock.now - startedAt).milliseconds)ms",
                category: .search)
            if loadingMore {
                await correlator.prime(fetched.map(\.stub))
                try Task.checkCancellation()

                entries.append(contentsOf: fetched)
            } else {
                entries = fetched
            }
            prefetchIDs = Set(entries.suffix(prefetchDistance).map(\.id))
            batch = requested
            cursor = result.next
            hasMore = result.next != nil
            failure = nil
            correlator.observe(entries.map(\.stub), immediate: !loadingMore)
        } catch is CancellationError {
        } catch let urlError as URLError where urlError.code == .cancelled {
        } catch {
            failure = Failure(error, fallback: "Couldn't Load")
            AppLog.shared.log(
                "search failed for '\(source.descriptor.slug)' - \(error)", level: .error,
                category: .search)
        }

        if loadingMore { isLoadingMore = false } else { isLoading = false }
    }

    private func resetPagination() {
        cursor = nil
        batch = 1
        entries = []
        prefetchIDs = []
        hasMore = true
        failure = nil
    }
}

private struct SearchState: Equatable {
    let text: String
    let filters: [FilterSelection]
    let sort: SortSelection?
}
