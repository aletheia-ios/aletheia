//
//  SearchViewModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Synchronization
import Testing

@testable import Aletheia

@MainActor
@Suite("SearchViewModel", .timeLimit(.minutes(1)))
struct SearchViewModelTests {

    private final class Flaky: SourceService {
        let base: FakeSource
        let empty: Bool
        private let attempts = Mutex(0)

        init(_ base: FakeSource, empty: Bool = false) {
            self.base = base
            self.empty = empty
        }

        var descriptor: SourceDescriptor { base.descriptor }
        var capabilities: Set<SourceCapability> { base.capabilities }

        func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
            let attempt = attempts.withLock { count in
                count += 1
                return count
            }
            if attempt == 1 {
                if empty { return SearchPage(items: [], next: nil) }
                throw NetworkError.offline
            }
            return try await base.search(query)
        }

        func details(seriesSlug: String) async throws -> SeriesDetail {
            try await base.details(seriesSlug: seriesSlug)
        }

        func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
            try await base.chapters(seriesSlug: seriesSlug)
        }

        func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
            []
        }

        func pingURL() async -> URL {
            Seed.url
        }
    }

    @discardableResult
    nonisolated private func record(
        _ slug: String,
        visibility: SearchVisibility = .unset,
        disabled: Bool = false,
        locked: Bool = false,
        in db: Database
    ) throws -> SourceRecord {
        var record = SourceRecord(
            slug: slug, name: slug, hash: "", baseURL: Seed.url, referer: Seed.url,
            disabled: disabled, hideFromSearch: visibility, requiresFaceId: locked)
        try record.insert(db)
        return record
    }

    private func source(_ slug: String, rating: ContentRating = .mixed, stubs: Int = 1)
        -> FakeSource
    {
        var source = FakeSource(slug: slug, rating: rating)
        source.stubs = (0..<stubs).map {
            SeriesStub(slug: "\(slug).\($0)", title: "\($0)", cover: nil)
        }
        return source
    }

    private func model() -> SearchViewModel {
        let vm = SearchViewModel()
        vm.debounce = .zero
        vm.recents = nil
        return vm
    }

    private func search(_ vm: SearchViewModel, expecting ids: [String]) async {
        vm.query = "x"
        await until {
            vm.sections.map(\.id) == ids && vm.sections.allSatisfy { $0.phase != .searching }
        }
    }

    @Test
    func sectionsExcludeHiddenAndDisabled() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            try record("moe.test.plain", in: db)
            try record("moe.test.hidden", visibility: .hidden, in: db)
            try record("moe.test.disabled", disabled: true, in: db)
            try record("moe.test.adult", in: db)
            try record("moe.test.adultshown", visibility: .shown, in: db)
        }
        let vm = model()
        vm.configure(
            sources: [
                source("moe.test.plain"), source("moe.test.hidden"), source("moe.test.disabled"),
                source("moe.test.adult", rating: .adult),
                source("moe.test.adultshown", rating: .adult),
            ],
            database: client)

        await search(vm, expecting: ["moe.test.plain", "moe.test.adultshown"])

        #expect(vm.active)
        #expect(vm.submitted == "x")
        #expect(vm.sections.map(\.id) == ["moe.test.plain", "moe.test.adultshown"])
        #expect(vm.hiddenAdultCount == 1)
    }

    @Test
    func lockedSource() async throws {
        let client = try DatabaseClient(inMemory: ())
        let locked = try await client.writer.write { db in
            try record("moe.test.locked", locked: true, in: db)
        }
        let vm = model()
        vm.configure(sources: [source("moe.test.locked")], database: client)

        await search(vm, expecting: ["moe.test.locked"])
        await until { !vm.lockedSources.isEmpty }

        #expect(vm.sections.map(\.id) == ["moe.test.locked"])
        #expect(vm.lockedSources == ["moe.test.locked": locked.id!])
    }

    @Test
    func perSectionOutcome() async throws {
        let client = try DatabaseClient(inMemory: ())
        var failing = source("moe.test.failing")
        failing.failure = NetworkError.offline
        let vm = model()
        vm.configure(sources: [source("moe.test.ok", stubs: 2), failing], database: client)

        await search(vm, expecting: ["moe.test.ok", "moe.test.failing"])

        #expect(vm.sections.map(\.phase) == [.loaded, .failed])
        #expect(vm.sections[0].stubs.map(\.slug) == ["moe.test.ok.0", "moe.test.ok.1"])
        #expect(!vm.sections[0].hasMore)
        #expect(vm.sections[0].failure == nil)
        #expect(vm.sections[1].stubs.isEmpty)
        #expect(
            vm.sections[1].failure == Failure(NetworkError.offline, fallback: "Couldn't Search"))
        #expect(!vm.allEmpty)
        #expect(!vm.noSources)
    }

    @Test
    func allSourcesExcluded() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            try record("moe.test.hidden", visibility: .hidden, in: db)
            try record("moe.test.disabled", disabled: true, in: db)
        }
        let vm = model()
        vm.configure(
            sources: [source("moe.test.hidden"), source("moe.test.disabled")], database: client)

        vm.query = "x"
        await until { vm.active && vm.sections.isEmpty }

        #expect(vm.noSources)
        #expect(!vm.allEmpty)
    }

    @Test
    func noSourcesInstalled() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model()
        vm.configure(sources: [], database: client)

        vm.query = "x"
        await until { vm.active }

        #expect(vm.noSources)
        #expect(vm.submitted == "x")
    }

    @Test
    func capped() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model()
        vm.configure(sources: [source("moe.test.many", stubs: 12)], database: client)

        await search(vm, expecting: ["moe.test.many"])

        #expect(vm.sections[0].stubs.count == SearchViewModel.limit)
        #expect(vm.sections[0].hasMore)
    }

    @Test
    func allEmpty() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model()
        vm.configure(
            sources: [source("moe.test.a", stubs: 0), source("moe.test.b", stubs: 0)],
            database: client)

        await search(vm, expecting: ["moe.test.a", "moe.test.b"])

        #expect(vm.allEmpty)
    }

    @Test
    func retry() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model()
        vm.configure(sources: [Flaky(source("moe.test.flaky", stubs: 2))], database: client)
        await search(vm, expecting: ["moe.test.flaky"])

        vm.retry("moe.test.flaky")
        await until { vm.sections.first?.phase == .loaded }

        #expect(vm.sections[0].phase == .loaded)
        #expect(vm.sections[0].stubs.count == 2)
        #expect(vm.sections[0].failure == nil)
    }

    @Test
    func retryEmpty() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model()
        vm.configure(
            sources: [Flaky(source("moe.test.sparse", stubs: 2), empty: true)], database: client)
        await search(vm, expecting: ["moe.test.sparse"])
        #expect(vm.sections[0].stubs.isEmpty)

        vm.retry("moe.test.sparse")
        await until { vm.sections.first?.stubs.count == 2 }

        #expect(vm.sections[0].phase == .loaded)
        #expect(vm.sections[0].stubs.count == 2)
    }

    @Test
    func retryLoaded() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model()
        vm.configure(sources: [source("moe.test.ok")], database: client)
        await search(vm, expecting: ["moe.test.ok"])

        vm.retry("moe.test.ok")

        #expect(vm.sections[0].phase == .loaded)
    }

    @Test
    func clear() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model()
        vm.configure(sources: [source("moe.test.ok")], database: client)
        await search(vm, expecting: ["moe.test.ok"])

        vm.query = ""

        #expect(!vm.active)
        #expect(vm.sections.isEmpty)
        #expect(vm.submitted.isEmpty)
    }

    @Test
    func showingSourceReruns() async throws {
        let client = try DatabaseClient(inMemory: ())
        var hidden = try await client.writer.write { db in
            try record("moe.test.plain", in: db)
            return try record("moe.test.hidden", visibility: .hidden, in: db)
        }
        let vm = model()
        vm.configure(
            sources: [source("moe.test.plain"), source("moe.test.hidden")], database: client)
        await search(vm, expecting: ["moe.test.plain"])

        hidden.hideFromSearch = .shown
        try await client.writer.write { [hidden] db in try hidden.update(db) }
        await until {
            vm.sections.map(\.id) == ["moe.test.plain", "moe.test.hidden"]
                && vm.sections.allSatisfy { $0.phase == .loaded }
        }

        #expect(vm.sections.map(\.id) == ["moe.test.plain", "moe.test.hidden"])
    }

    @Test
    func recordsIntoStore() async throws {
        let client = try DatabaseClient(inMemory: ())
        _ = try await client.writer.write { db in try record("moe.test.plain", in: db) }
        let store = RecentSearches(key: "test.recent.\(UUID().uuidString)")
        defer { store.clear() }
        let vm = model()
        vm.recents = store
        vm.configure(sources: [source("moe.test.plain")], database: client)

        vm.query = "solo leveling"
        await until { vm.sections.allSatisfy { $0.phase == .loaded } && vm.active }

        #expect(store.entries == ["solo leveling"])
    }
}
