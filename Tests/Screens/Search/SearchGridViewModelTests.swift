//
//  SearchGridViewModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Observation
import Testing

@testable import Aletheia

@MainActor
@Suite("SearchGridViewModel", .timeLimit(.minutes(1)))
struct SearchGridViewModelTests {

    private let filters: [SourceFilter] = [
        .select(
            id: "status", name: "Status",
            options: [.init(id: "ongoing", name: "Ongoing"), .init(id: "done", name: "Completed")]),
        .multiSelect(
            id: "genre", name: "Genre",
            options: [
                .init(id: "action", name: "Action"),
                .init(id: "ecchi", name: "Ecchi", sensitivity: .suggestive),
                .init(id: "hentai", name: "Hentai", sensitivity: .adult),
            ],
            canExclude: true),
        .text(id: "author", name: "Author"),
    ]

    private let sort = SourceFilter.Sort(
        options: [.init(id: "latest", name: "Latest"), .init(id: "popular", name: "Popular")],
        defaultSort: "latest")

    private func source(rating: ContentRating = .mixed) -> FakeSource {
        FakeSource(rating: rating, filters: filters, sort: sort)
    }

    private func model(_ source: FakeSource, query: String = "solo") throws -> SearchGridViewModel {
        SearchGridViewModel(
            source: source, query: query, database: try DatabaseClient(inMemory: ()))
    }

    @Test
    func select() throws {
        let vm = try model(source())

        vm.setSelection(.select(id: "status", optionID: "done"), for: "status")

        #expect(vm.activeFilterCount == 1)
        #expect(vm.applied.map(\.name) == ["Completed"])
        #expect(vm.selection(for: "status") == .select(id: "status", optionID: "done"))
    }

    @Test
    func multiSelect() throws {
        let vm = try model(source())

        vm.setSelection(
            .multiSelect(id: "genre", included: ["action", "ecchi"], excluded: ["hentai"]),
            for: "genre")

        #expect(vm.activeFilterCount == 3)
        #expect(vm.applied.map(\.name) == ["Action", "Ecchi", "Hentai"])
        #expect(vm.applied.map(\.excluded) == [false, false, true])
    }

    @Test
    func emptyText() throws {
        let vm = try model(source())

        vm.setSelection(.text(id: "author", value: ""), for: "author")

        #expect(vm.activeFilterCount == 0)
        #expect(vm.applied.isEmpty)
    }

    @Test
    func clearSelection() throws {
        let vm = try model(source())
        vm.setSelection(.select(id: "status", optionID: "done"), for: "status")

        vm.setSelection(nil, for: "status")

        #expect(vm.filters.isEmpty)
        #expect(vm.activeFilterCount == 0)
    }

    @Test
    func replaceSelection() throws {
        let vm = try model(source())
        vm.setSelection(.select(id: "status", optionID: "done"), for: "status")

        vm.setSelection(.select(id: "status", optionID: "ongoing"), for: "status")

        #expect(vm.filters == [.select(id: "status", optionID: "ongoing")])
    }

    @Test
    func removeOneChip() throws {
        let vm = try model(source())
        vm.setSelection(
            .multiSelect(id: "genre", included: ["action", "ecchi"], excluded: []), for: "genre")
        let chip = try #require(vm.applied.first { $0.optionID == "action" })

        vm.remove(chip)

        #expect(vm.filters == [.multiSelect(id: "genre", included: ["ecchi"], excluded: [])])
    }

    @Test
    func removeLastChip() throws {
        let vm = try model(source())
        vm.setSelection(.multiSelect(id: "genre", included: ["action"], excluded: []), for: "genre")
        let chip = try #require(vm.applied.first)

        vm.remove(chip)

        #expect(vm.filters.isEmpty)
    }

    @Test
    func removeSelectChip() throws {
        let vm = try model(source())
        vm.setSelection(.select(id: "status", optionID: "done"), for: "status")
        let chip = try #require(vm.applied.first)

        vm.remove(chip)

        #expect(vm.filters.isEmpty)
    }

    @Test
    func defaultSort() throws {
        let vm = try model(source())

        #expect(vm.isDefaultSort)
        #expect(vm.selectedSortID == nil)
        #expect(vm.selectedSortName == "Latest")
        #expect(vm.defaultSortName == "Automatic (Latest)")
    }

    @Test
    func chooseSort() throws {
        let vm = try model(source())

        vm.selectSort("popular")

        #expect(!vm.isDefaultSort)
        #expect(vm.selectedSortID == "popular")
        #expect(vm.selectedSortName == "Popular")
    }

    @Test
    func resetSort() throws {
        let vm = try model(source())
        vm.selectSort("popular")

        vm.selectSort(nil)

        #expect(vm.isDefaultSort)
        #expect(vm.selectedSortName == "Latest")
    }

    @Test
    func clearFilters() throws {
        let vm = try model(source())
        vm.setSelection(.select(id: "status", optionID: "done"), for: "status")
        vm.setSelection(.multiSelect(id: "genre", included: ["hentai"], excluded: []), for: "genre")
        vm.selectSort("popular")

        vm.clearFilters()

        #expect(vm.filters.isEmpty)
        #expect(vm.sort == nil)
        #expect(vm.activeFilterCount == 0)
        #expect(!vm.gateOpen)
    }

    @Test
    func gateShut() throws {
        let vm = try model(source())

        #expect(!vm.isAdultSource)
        #expect(!vm.gateOpen)
    }

    @Test
    func gateOpens() throws {
        let vm = try model(source())

        vm.setSelection(.multiSelect(id: "genre", included: ["hentai"], excluded: []), for: "genre")

        #expect(vm.gateOpen)
    }

    @Test
    func suggestiveKeepsGateShut() throws {
        let vm = try model(source())

        vm.setSelection(.multiSelect(id: "genre", included: ["ecchi"], excluded: []), for: "genre")

        #expect(!vm.gateOpen)
    }

    @Test
    func excludedAdultKeepsGateShut() throws {
        let vm = try model(source())

        vm.setSelection(.multiSelect(id: "genre", included: [], excluded: ["hentai"]), for: "genre")

        #expect(!vm.gateOpen)
    }

    @Test
    func removingAdultChipShutsGate() throws {
        let vm = try model(source())
        vm.setSelection(
            .multiSelect(id: "genre", included: ["hentai", "action"], excluded: []), for: "genre")
        let chip = try #require(vm.applied.first { $0.optionID == "hentai" })

        vm.remove(chip)

        #expect(!vm.gateOpen)
    }

    @Test
    func adultSourceGateOpen() throws {
        let vm = try model(source(rating: .adult))

        #expect(vm.isAdultSource)
        #expect(vm.gateOpen)
    }

    private let adultStub = SeriesStub(slug: "a", title: "A", cover: nil, adult: true)
    private let cleanStub = SeriesStub(slug: "c", title: "C", cover: nil)

    @Test
    func obscuresUntilRevealed() throws {
        let vm = try model(source())
        vm.setSelection(.multiSelect(id: "genre", included: ["hentai"], excluded: []), for: "genre")

        #expect(vm.obscures(adultStub))

        vm.revealed = true

        #expect(!vm.obscures(adultStub))
    }

    @Test
    func newQueryReblurs() throws {
        let vm = try model(source())
        vm.setSelection(.multiSelect(id: "genre", included: ["hentai"], excluded: []), for: "genre")
        vm.revealed = true

        vm.searchText = "other"

        #expect(vm.obscures(adultStub))
    }

    @Test
    func cleanStubNeverObscured() throws {
        let vm = try model(source(rating: .adult))

        #expect(vm.gateOpen)
        #expect(!vm.obscures(cleanStub))
    }

    @Test
    func shutGateDoesNotObscure() throws {
        let vm = try model(source())

        #expect(!vm.obscures(adultStub))
    }

    @Test
    func presetSeeds() throws {
        let preset = SourcePreset(
            id: "adult", name: "Adult", order: 0,
            filters: [.multiSelect(id: "genre", included: ["hentai"], excluded: [])],
            sort: SortSelection(optionID: "popular"))

        let vm = SearchGridViewModel(
            source: source(), preset: preset, database: try DatabaseClient(inMemory: ()))

        #expect(vm.title == "Adult")
        #expect(vm.filters == preset.filters)
        #expect(vm.selectedSortID == "popular")
        #expect(vm.gateOpen)
        #expect(!vm.supportsSort)
        #expect(!vm.isIdle)
    }

    @Test
    func routedPreset() throws {
        let preset = SourcePreset(id: "popular", name: "Popular", order: 0, route: "popular")

        let vm = SearchGridViewModel(
            source: source(), preset: preset, database: try DatabaseClient(inMemory: ()))

        #expect(vm.route == "popular")
        #expect(!vm.supportsSearch)
        #expect(!vm.supportsRefine)
    }

    @Test
    func lazyFilters() async throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("filters-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        try JSONEncoder().encode(filters).write(to: file)
        let vm = try model(FakeSource(filterFile: file, sort: sort))
        let before = vm.supportsRefine

        await vm.loadFilters()

        #expect(!before)
        #expect(vm.supportsRefine)
        #expect(vm.supportedFilters.map(\.id) == ["status", "genre", "author"])
    }

    @Test
    func idle() throws {
        let vm = try model(source(), query: "  ")

        #expect(vm.isIdle)
    }

    @Test
    func loadsResults() async throws {
        var fake = source()
        fake.stubs = [
            SeriesStub(slug: "a", title: "A", cover: nil),
            SeriesStub(slug: "b", title: "B", cover: nil),
        ]
        let vm = try model(fake)

        vm.retry()
        await until { vm.entries.count == 2 && !vm.isLoading }

        #expect(vm.entries.map(\.stub.slug) == ["a", "b"])
        #expect(vm.entries.allSatisfy { $0.page == 1 })
        #expect(!vm.hasMore)
        #expect(vm.failure == nil)
    }

    @Test
    func failure() async throws {
        var fake = source()
        fake.stubs = [SeriesStub(slug: "a", title: "A", cover: nil)]
        fake.failure = NetworkError.offline
        let vm = try model(fake)

        vm.retry()
        await until { vm.failure != nil && !vm.isLoading }

        #expect(vm.failure != nil)
        #expect(vm.entries.isEmpty)
    }

    @Test
    func clearingTextEmptiesGrid() async throws {
        var fake = source()
        fake.stubs = [SeriesStub(slug: "moe.test.source.0", title: "0", cover: nil)]
        let vm = try model(fake)
        vm.startObserving()
        await until { vm.entries.count == 1 && !vm.isLoading }

        vm.searchText = ""
        await until { vm.entries.isEmpty }

        #expect(vm.entries.isEmpty)
        vm.stopObserving()
    }

    private func observing(_ fake: FakeSource, through gate: Gate) async throws
        -> SearchGridViewModel
    {
        let vm = try model(fake)
        vm.debounce = { await gate.wait() }
        vm.startObserving()
        await until { gate.waiting == 1 && vm.entries.count == 1 && !vm.isLoading }
        gate.open()
        await until { gate.waiting == 0 }
        return vm
    }

    @Test
    func quickChangesSearchOnce() async throws {
        var fake = source()
        fake.stubs = [SeriesStub(slug: "moe.test.source.0", title: "0", cover: nil)]
        let gate = Gate()
        let vm = try await observing(fake, through: gate)

        vm.searchText = "a"
        await until { gate.waiting == 1 }
        vm.searchText = "ab"
        await until { gate.waiting == 2 }
        vm.searchText = "abc"
        await until { gate.waiting == 3 }
        gate.open()
        await until { gate.waiting == 0 && vm.entries.count == 1 && !vm.isLoading }

        #expect(fake.searches.queries.map(\.text) == ["solo", "abc"])
        vm.stopObserving()
    }

    @Test
    func revertedChangeKeepsGrid() async throws {
        var fake = source()
        fake.stubs = [SeriesStub(slug: "moe.test.source.0", title: "0", cover: nil)]
        let gate = Gate()
        let vm = try await observing(fake, through: gate)

        vm.searchText = "solox"
        await until { gate.waiting == 1 }
        vm.searchText = "solo"
        await until { gate.waiting == 2 }
        gate.open()
        await until { gate.waiting == 0 }

        #expect(vm.entries.count == 1)
        #expect(fake.searches.queries.count == 1)
        vm.stopObserving()
    }

    @Test
    func stoppingDropsPendingChange() async throws {
        var fake = source()
        fake.stubs = [SeriesStub(slug: "moe.test.source.0", title: "0", cover: nil)]
        let gate = Gate()
        let vm = try await observing(fake, through: gate)
        vm.searchText = "other"
        await until { gate.waiting == 1 }

        vm.stopObserving()
        gate.open()
        await until { gate.waiting == 0 }

        #expect(vm.entries.count == 1)
        #expect(fake.searches.queries.count == 1)
    }
}

@MainActor
@Observable
private final class Gate {
    private(set) var waiting = 0
    @ObservationIgnored private var parked: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        waiting += 1
        await withCheckedContinuation { parked.append($0) }
        waiting -= 1
    }

    func open() {
        let released = parked
        parked = []
        for continuation in released { continuation.resume() }
    }
}
