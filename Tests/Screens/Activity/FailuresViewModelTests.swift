//
//  FailuresViewModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@MainActor
@Suite("FailuresViewModel", .timeLimit(.minutes(1)))
struct FailuresViewModelTests {

    private func model(_ client: DatabaseClient) -> FailuresViewModel {
        let registry = Compositor.Registry(sources: [], database: client)
        let authority = TrackerAuthority(
            network: NetworkService(), services: [:],
            keychain: KeychainStore(service: "moe.aletheia.tests.\(UUID())"))
        return FailuresViewModel(
            database: client,
            registry: registry,
            refresher: Compositor.Refresh(database: client, registry: registry),
            trackers: Compositor.Trackers(database: client, authority: authority, services: [:]))
    }

    private nonisolated static func failing(
        _ slug: String, series: SeriesRecord, source: SourceRecord, attempted: TimeInterval,
        in db: Database
    ) throws {
        var origin = try Seed.origin(slug, series: series, source: source, in: db)
        origin.fetchError = "offline"
        origin.fetchAttemptedDate = Date(timeIntervalSince1970: attempted)
        try origin.update(db)
    }

    private func seed(_ client: DatabaseClient) async throws {
        try await client.writer.write { db in
            let one = try Seed.source("moe.test.one", in: db)
            let two = try Seed.source("moe.test.two", in: db)
            let alpha = try Seed.series(title: "Alpha", in: db)
            let beta = try Seed.series(title: "Beta", in: db)
            let gone = try Seed.series(title: "Gone", inLibrary: false, in: db)
            try Self.failing("alpha-one", series: alpha, source: one, attempted: 100, in: db)
            try Self.failing("alpha-two", series: alpha, source: two, attempted: 300, in: db)
            try Self.failing("beta-one", series: beta, source: one, attempted: 200, in: db)
            try Self.failing("gone-one", series: gone, source: one, attempted: 400, in: db)
            try Seed.origin("beta-two", series: beta, source: two, in: db)
        }
    }

    @Test
    func observe() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await seed(client)
        let vm = model(client)

        vm.observe()

        await until { vm.entries != nil }
        #expect(vm.entries?.map(\.slug) == ["alpha-two", "beta-one", "alpha-one"])
        #expect(vm.entries?.first?.sourceSlug == "moe.test.two")
        #expect(vm.entries?.first?.title == "Alpha")
        #expect(!vm.isEmpty)
    }

    @Test
    func sectionsBySource() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await seed(client)
        let vm = model(client)
        vm.observe()
        await until { vm.entries != nil }

        let sections = vm.sections(by: .source)

        #expect(sections.map(\.id) == ["moe.test.one", "moe.test.two"])
        #expect(sections.map(\.count) == [2, 1])
        #expect(sections.first?.entries.map(\.title) == ["Alpha", "Beta"])
        #expect(sections.first?.sourceSlug == "moe.test.one")
    }

    @Test
    func sectionsBySeries() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await seed(client)
        let vm = model(client)
        vm.observe()
        await until { vm.entries != nil }

        let sections = vm.sections(by: .series)

        #expect(sections.map(\.title) == ["Alpha", "Beta"])
        #expect(sections.first?.entries.map(\.sourceName) == ["moe.test.one", "moe.test.two"])
        #expect(sections.allSatisfy { $0.sourceSlug == nil })
    }

    @Test
    func storedSections() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await seed(client)
        let vm = model(client)
        vm.observe()
        await until { vm.entries != nil }

        #expect(vm.sections == vm.sections(by: .source))

        vm.grouping = .series

        #expect(vm.sections == vm.sections(by: .series))

        try await client.writer.write { db in
            let one = try #require(
                try SourceRecord.filter(Column("slug") == "moe.test.one").fetchOne(db))
            let delta = try Seed.series(title: "Delta", in: db)
            try Self.failing("delta-one", series: delta, source: one, attempted: 500, in: db)
        }
        await until { vm.entries?.count == 4 }

        #expect(vm.sections.count == 3)
        #expect(vm.sections == vm.sections(by: .series))
    }

    @Test
    func markers() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let one = try Seed.source("moe.test.one", in: db)
            let two = try Seed.source("moe.test.two", in: db)
            let alpha = try Seed.series(title: "Alpha", in: db)
            let beta = try Seed.series(title: "Beta", in: db)
            try Self.failing("y1YN", series: alpha, source: one, attempted: 100, in: db)
            try Self.failing("Ockd", series: alpha, source: one, attempted: 200, in: db)
            try Self.failing("alpha-two", series: alpha, source: two, attempted: 300, in: db)
            try Self.failing("beta-one", series: beta, source: one, attempted: 400, in: db)
        }
        let vm = model(client)
        vm.observe()
        await until { vm.entries != nil }

        let bySource = vm.sections(by: .source)
        let bySeries = vm.sections(by: .series)

        let marked = { (sections: [FailuresViewModel.Section]) in
            Set(
                sections.flatMap { section in section.entries.compactMap { section.markers[$0.id] }
                })
        }
        #expect(marked(bySource) == ["y1YN", "Ockd"])
        #expect(marked(bySeries) == ["y1YN", "Ockd"])
    }

    @Test
    func links() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let alpha = try Seed.series(title: "Alpha", in: db)
            let beta = try Seed.series(title: "Beta", in: db)
            var failed = SeriesTrackerRecord(
                seriesId: alpha.id!, tracker: .anilist, remoteId: 1, remoteTitle: "Alpha",
                remoteStatus: .reading, remoteProgress: 0)
            failed.syncError = "denied"
            try failed.insert(db)
            var queued = SeriesTrackerRecord(
                seriesId: beta.id!, tracker: .anilist, remoteId: 2, remoteTitle: "Beta",
                remoteStatus: .reading, remoteProgress: 0)
            queued.pendingProgress = 3
            try queued.insert(db)
        }
        let vm = model(client)

        vm.observe()

        await until { vm.outstanding != nil }
        #expect(vm.outstanding?.count == 2)
        #expect(vm.links?.map(\.remoteTitle) == ["Alpha"])
        #expect(vm.outstanding?.first { $0.remoteTitle == "Beta" }?.isWaiting == true)
    }

    @Test
    func releaseEndsObservation() async throws {
        var vm: FailuresViewModel? = model(try DatabaseClient(inMemory: ()))
        vm?.observe()
        let stream = try #require(vm?.stream)
        await until { [weak vm] in vm?.outstanding != nil }

        vm = nil

        await stream.value
    }
}
