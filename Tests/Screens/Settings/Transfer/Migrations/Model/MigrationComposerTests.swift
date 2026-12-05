//
//  MigrationComposerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Tagged
import Testing

@testable import Aletheia

private struct StubSource: MigrationSource {
    var entries: [SourceMigrationEntry] = []
    var failure: (any Error)?

    func fetch() async throws -> [SourceMigrationEntry] {
        if let failure { throw failure }
        return entries
    }
}

private actor StubSearcher: MigrationSearching {
    var matches: [String: MigrationMatch] = [:]
    private(set) var calls: [(title: String, slugs: [String])] = []

    init(matches: [String: MigrationMatch] = [:]) {
        self.matches = matches
    }

    func search(title: String, in sources: [Source]) async -> MigrationMatch {
        calls.append((title, sources.map(\.descriptor.slug)))
        return matches[title] ?? .notFound
    }
}

private actor StubCommitter: MigrationCommitting {
    let outcome: MigrationOutcome
    private(set) var commits: [(entry: SourceMigrationEntry, candidate: MigrationCandidate)] = []

    init(outcome: MigrationOutcome = .saved) {
        self.outcome = outcome
    }

    func commit(_ entry: SourceMigrationEntry, candidate: MigrationCandidate) async
        -> MigrationOutcome
    {
        commits.append((entry, candidate))
        return outcome
    }
}

@MainActor
@Suite("MigrationComposer")
struct MigrationComposerTests {

    private static func entry(
        _ id: Int64, _ title: String, attached: Set<String> = []
    ) -> SourceMigrationEntry {
        SourceMigrationEntry(
            id: OriginRecord.ID(rawValue: id), seriesId: SeriesRecord.ID(rawValue: id),
            title: title,
            cover: nil, attachedSourceSlugs: attached)
    }

    private static func candidate(_ title: String, on slug: String = "beta") -> MigrationCandidate {
        MigrationCandidate(
            sourceSlug: slug, stub: SeriesStub(slug: title, title: title, cover: nil))
    }

    private func composer(
        entries: [SourceMigrationEntry],
        failure: (any Error)? = nil,
        searcher: StubSearcher = StubSearcher(),
        committer: StubCommitter = StubCommitter(),
        precheck: (([SourceMigrationEntry]) async -> Set<OriginRecord.ID>)? = nil,
        initialMatch: @escaping (SourceMigrationEntry) -> MigrationMatch = { _ in .idle }
    ) throws -> MigrationComposer<SourceMigrationEntry> {
        let client = try DatabaseClient(inMemory: ())
        let registry = Compositor.Registry(
            sources: [FakeSource(slug: "alpha"), FakeSource(slug: "beta")], database: client)
        return MigrationComposer(
            source: StubSource(entries: entries, failure: failure),
            searching: searcher,
            committing: committer,
            registry: registry,
            precheck: precheck,
            initialMatch: initialMatch
        )
    }

    @Test
    func start() async throws {
        let entries = [Self.entry(1, "One"), Self.entry(2, "Two")]
        let composer = try composer(
            entries: entries, precheck: { _ in [OriginRecord.ID(rawValue: 2)] },
            initialMatch: { $0.title == "One" ? .notFound : .idle })

        await composer.start()

        #expect(composer.rows.map(\.entry) == entries)
        #expect(composer.rows.map(\.precheckMatched) == [false, true])
        #expect(composer.rows[0].match == .notFound)
        #expect(composer.count(for: .remaining) == 1)
        #expect(composer.count(for: .precheckMatched) == 1)
        #expect(composer.loadFailure == nil)
        #expect(composer.loaded)
    }

    @Test
    func filtersWithoutPrecheck() throws {
        let composer = try composer(entries: [])

        let filters = composer.filters

        #expect(filters == [.remaining, .saved, .failed])
    }

    @Test
    func filtersWithPrecheck() throws {
        let composer = try composer(entries: [], precheck: { _ in [] })

        let filters = composer.filters

        #expect(filters == [.remaining, .precheckMatched, .saved, .failed])
    }

    @Test
    func startFailure() async throws {
        let composer = try composer(entries: [], failure: NetworkError.offline)

        await composer.start()

        #expect(composer.rows.isEmpty)
        #expect(composer.loadFailure != nil)
        #expect(!composer.loaded)
    }

    @Test
    func search() async throws {
        let found = MigrationMatch.found([Self.candidate("One")], selected: Self.candidate("One"))
        let searcher = StubSearcher(matches: ["One": found])
        let composer = try composer(entries: [Self.entry(1, "One")], searcher: searcher)
        await composer.start()
        composer.toggleSource("beta")

        await composer.search(OriginRecord.ID(rawValue: 1))

        #expect(composer.rows[0].match == found)
        #expect(await searcher.calls.map(\.slugs) == [["beta"]])
    }

    @Test
    func searchQuery() async throws {
        let searcher = StubSearcher()
        let composer = try composer(entries: [Self.entry(1, "One")], searcher: searcher)
        await composer.start()

        await composer.search(OriginRecord.ID(rawValue: 1), query: "Other")

        #expect(await searcher.calls.map(\.title) == ["Other"])
        #expect(composer.rows[0].match == .notFound)
    }

    @Test
    func select() async throws {
        let candidates = [Self.candidate("One"), Self.candidate("One Again")]
        let composer = try composer(
            entries: [Self.entry(1, "One")],
            initialMatch: { _ in .found(candidates, selected: nil) })
        await composer.start()

        composer.select(candidates[1], for: OriginRecord.ID(rawValue: 1))

        #expect(composer.rows[0].match == .found(candidates, selected: candidates[1]))
        #expect(composer.rows[0].canSave)
    }

    @Test
    func deselect() async throws {
        let candidates = [Self.candidate("One"), Self.candidate("One Again")]
        let composer = try composer(
            entries: [Self.entry(1, "One")],
            initialMatch: { _ in .found(candidates, selected: candidates[0]) })
        await composer.start()

        composer.select(candidates[0], for: OriginRecord.ID(rawValue: 1))

        #expect(composer.rows[0].match == .found(candidates, selected: nil))
        #expect(!composer.rows[0].canSave)
        #expect(composer.rows[0].canSkip)
    }

    @Test
    func save() async throws {
        let pick = Self.candidate("One")
        let committer = StubCommitter()
        let composer = try composer(
            entries: [Self.entry(1, "One")], committer: committer,
            initialMatch: { _ in .found([pick], selected: pick) })
        await composer.start()

        await composer.save(OriginRecord.ID(rawValue: 1))

        let commits = await committer.commits
        #expect(commits.map(\.entry.id) == [OriginRecord.ID(rawValue: 1)])
        #expect(commits.map(\.candidate) == [pick])
        #expect(composer.rows[0].outcome == .saved)
        #expect(!composer.rows[0].saving)
        #expect(composer.savedCount == 1)
        #expect(composer.count(for: .remaining) == 0)
    }

    @Test
    func saveWithoutPick() async throws {
        let committer = StubCommitter()
        let composer = try composer(entries: [Self.entry(1, "One")], committer: committer)
        await composer.start()

        await composer.save(OriginRecord.ID(rawValue: 1))

        #expect(await committer.commits.isEmpty)
        #expect(composer.rows[0].outcome == nil)
    }

    @Test
    func skipFailedSave() async throws {
        let pick = Self.candidate("One")
        let composer = try composer(
            entries: [Self.entry(1, "One")], committer: StubCommitter(outcome: .failed("Offline")),
            initialMatch: { _ in .found([pick], selected: pick) })
        await composer.start()
        await composer.save(OriginRecord.ID(rawValue: 1))

        composer.skip(OriginRecord.ID(rawValue: 1))

        #expect(composer.rows[0].outcome == .skipped("Offline"))
        #expect(composer.skippedCount == 1)
    }

    @Test
    func skipNotFound() async throws {
        let composer = try composer(
            entries: [Self.entry(1, "One")], initialMatch: { _ in .notFound })
        await composer.start()

        composer.skip(OriginRecord.ID(rawValue: 1))

        #expect(composer.rows[0].outcome == .skipped("No match found."))
    }

    @Test
    func skipFound() async throws {
        let pick = Self.candidate("One")
        let composer = try composer(
            entries: [Self.entry(1, "One")], initialMatch: { _ in .found([pick], selected: pick) })
        await composer.start()

        composer.skip(OriginRecord.ID(rawValue: 1))

        #expect(composer.rows[0].outcome == .skipped("Skipped by you."))
        #expect(composer.count(for: .remaining) == 0)
        #expect(composer.skippedCount == 1)
    }

    @Test
    func skipIdle() async throws {
        let composer = try composer(entries: [Self.entry(1, "One")])
        await composer.start()

        composer.skip(OriginRecord.ID(rawValue: 1))

        #expect(composer.rows[0].outcome == nil)
    }

    @Test
    func unskip() async throws {
        let pick = Self.candidate("One")
        let composer = try composer(
            entries: [Self.entry(1, "One")], initialMatch: { _ in .found([pick], selected: pick) })
        await composer.start()
        composer.skip(OriginRecord.ID(rawValue: 1))

        composer.unskip(OriginRecord.ID(rawValue: 1))

        #expect(composer.rows[0].outcome == nil)
        #expect(composer.rows[0].match.selected == pick)
        #expect(composer.count(for: .remaining) == 1)
        #expect(composer.skippedCount == 0)
    }

    @Test
    func unskipFailedSave() async throws {
        let pick = Self.candidate("One")
        let composer = try composer(
            entries: [Self.entry(1, "One")], committer: StubCommitter(outcome: .failed("Offline")),
            initialMatch: { _ in .found([pick], selected: pick) })
        await composer.start()
        await composer.save(OriginRecord.ID(rawValue: 1))

        composer.unskip(OriginRecord.ID(rawValue: 1))

        #expect(composer.rows[0].outcome == .failed("Offline"))
    }

    @Test
    func paging() async throws {
        let composer = try composer(entries: (1...25).map { Self.entry($0, "Title \($0)") })
        await composer.start()

        composer.page = 1

        #expect(composer.pageCount == 2)
        #expect(composer.currentPageRows.map(\.entry.title) == (21...25).map { "Title \($0)" })

        composer.filter = .saved

        #expect(composer.page == 0)
        #expect(composer.pageCount == 0)
        #expect(composer.currentPageRows.isEmpty)
    }

    @Test
    func searchAll() async throws {
        let searcher = StubSearcher()
        let composer = try composer(
            entries: (1...25).map { Self.entry($0, "Title \($0)") }, searcher: searcher,
            initialMatch: { $0.title == "Title 1" ? .notFound : .idle })
        await composer.start()

        await composer.searchAllOnCurrentPage()

        #expect(await searcher.calls.map(\.title) == (2...20).map { "Title \($0)" })
        #expect(composer.rows[20].match == .idle)
    }

    @Test
    func searchLeavesOutAttached() async throws {
        let searcher = StubSearcher()
        let composer = try composer(
            entries: [Self.entry(1, "One", attached: ["alpha"])], searcher: searcher)
        composer.toggleSource("alpha")
        composer.toggleSource("beta")
        await composer.start()

        await composer.search(OriginRecord.ID(rawValue: 1))

        #expect(await searcher.calls.map(\.slugs) == [["beta"]])
    }

    @Test
    func coveredRow() async throws {
        let composer = try composer(entries: [Self.entry(1, "One", attached: ["alpha"])])
        composer.toggleSource("alpha")

        await composer.start()

        #expect(composer.rows[0].covered)
        #expect(composer.rows[0].canSkip)
        #expect(!composer.rows[0].canSave)
        #expect(composer.count(for: .remaining) == 1)
    }

    @Test
    func partiallyCoveredRow() async throws {
        let composer = try composer(entries: [Self.entry(1, "One", attached: ["alpha"])])
        composer.toggleSource("alpha")
        composer.toggleSource("beta")

        await composer.start()

        #expect(!composer.rows[0].covered)
    }

    @Test
    func coveredRowsSkipped() async throws {
        let searcher = StubSearcher()
        let composer = try composer(
            entries: [Self.entry(1, "One", attached: ["alpha"])], searcher: searcher)
        composer.toggleSource("alpha")
        await composer.start()

        await composer.searchAllOnCurrentPage()
        composer.skip(OriginRecord.ID(rawValue: 1))

        #expect(await searcher.calls.isEmpty)
        #expect(composer.count(for: .remaining) == 0)
        #expect(composer.skippedCount == 1)
    }
}
