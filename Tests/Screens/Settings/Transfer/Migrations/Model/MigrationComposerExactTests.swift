//
//  MigrationComposerExactTests.swift
//  Tests
//
//  Created by Angelo Carasig on 28/10/2026.
//

import Foundation
import Tagged
import Testing

@testable import Aletheia

private final class TaskBox: @unchecked Sendable {
    var task: Task<Void, Never>?
}

@MainActor
@Suite("MigrationComposer exact matches")
struct MigrationComposerExactTests {

    private static func entry(_ id: Int64, _ title: String) -> SourceMigrationEntry {
        SourceMigrationEntry(
            id: OriginRecord.ID(rawValue: id), seriesId: SeriesRecord.ID(rawValue: id),
            title: title,
            cover: nil)
    }

    private static func candidate(_ title: String) -> MigrationCandidate {
        MigrationCandidate(
            sourceSlug: "beta", stub: SeriesStub(slug: title, title: title, cover: nil))
    }

    private static func found(_ titles: [String], selected: String?) -> MigrationMatch {
        .found(titles.map(candidate), selected: selected.map(candidate))
    }

    private func composer(
        matches: [String: MigrationMatch],
        committer: HookedMigrationCommitter = HookedMigrationCommitter()
    ) async throws -> MigrationComposer<SourceMigrationEntry> {
        let client = try DatabaseClient(inMemory: ())
        let registry = Compositor.Registry(sources: [FakeSource(slug: "beta")], database: client)
        let entries = matches.keys.sorted().enumerated().map {
            Self.entry(Int64($0.offset + 1), $0.element)
        }
        let composer = MigrationComposer(
            source: FixedMigrationSource(entries: entries),
            searching: LiveMigrationSearcher(),
            committing: committer,
            registry: registry,
            initialMatch: { matches[$0.title] ?? .idle }
        )
        await composer.start()
        return composer
    }

    @Test
    func countsOnlySingleExact() async throws {
        let composer = try await composer(matches: [
            "Alpha": Self.found(["alpha", "Alpha Two"], selected: "alpha"),
            "Beta": Self.found(["Beta One", "Beta Two"], selected: "Beta Two"),
            "Gamma": Self.found(["Gamma", "GAMMA"], selected: "Gamma"),
            "Delta": Self.found(["Delta"], selected: nil),
            "Epsilon": .notFound,
        ])

        let titles = composer.exactOnCurrentPage.map(\.entry.title)

        #expect(titles == ["Alpha"])
    }

    @Test
    func savesExactRows() async throws {
        let committer = HookedMigrationCommitter()
        let composer = try await composer(
            matches: [
                "Alpha": Self.found(["Alpha"], selected: "Alpha"),
                "Beta": Self.found(["Beta One", "Beta Two"], selected: "Beta Two"),
            ], committer: committer)

        await composer.saveExactOnCurrentPage()

        #expect(await committer.committed == ["Alpha"])
        #expect(composer.savedCount == 1)
    }

    @Test
    func cancellationStopsBeforeNextRow() async throws {
        let committer = HookedMigrationCommitter()
        let composer = try await composer(
            matches: [
                "Alpha": Self.found(["Alpha"], selected: "Alpha"),
                "Beta": Self.found(["Beta"], selected: "Beta"),
                "Gamma": Self.found(["Gamma"], selected: "Gamma"),
            ], committer: committer)
        let box = TaskBox()
        await committer.setOnCommit { box.task?.cancel() }
        box.task = Task { await composer.saveExactOnCurrentPage() }

        await box.task?.value

        #expect(await committer.committed == ["Alpha"])
        #expect(composer.savedCount == 1)
    }
}
