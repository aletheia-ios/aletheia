//
//  UpdatesViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing
@testable import aletheia

@MainActor
@Suite("UpdatesViewModel")
struct UpdatesViewModelTests {

    private nonisolated static let added = Date(timeIntervalSince1970: 1_767_571_200)

    private func model(_ client: DatabaseClient, sources: [Source] = [FakeSource()]) -> UpdatesViewModel {
        let registry = Compositor.Registry(sources: sources, database: client)
        return UpdatesViewModel(
            database: client,
            assets: Compositor.Assets(database: client, registry: registry, network: NetworkService()),
            registry: registry)
    }

    private func eventually(_ condition: () throws -> Bool) async rethrows -> Bool {
        for _ in 0..<200 {
            if try condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return try condition()
    }

    @discardableResult
    private nonisolated static func updated(
        _ title: String, published: Date, source: SourceRecord, in db: Database
    ) throws -> SeriesRecord {
        let series = try Seed.series(title: title, configure: { $0.addedDate = added }, in: db)
        var chapter = try Seed.chapter(1, origin: Seed.origin(title, series: series, source: source, in: db), in: db)
        chapter.publishedDate = published
        try chapter.update(db)
        return series
    }

    @Test
    func observeExcludesHidden() async throws {
        let client = try DatabaseClient(inMemory: ())
        let shown = try await client.writer.write { db in
            let source = try Seed.source(in: db)
            let shown = try Self.updated("Alpha", published: Self.added.addingTimeInterval(86_400), source: source, in: db)
            let hidden = try Self.updated("Beta", published: Self.added.addingTimeInterval(86_400), source: source, in: db)
            var secret = CollectionRecord(name: "Secret", hideFromHome: true)
            try secret.insert(db)
            try Seed.member(hidden, of: secret, in: db)
            return shown
        }
        let vm = model(client)

        vm.observe()

        #expect(await eventually { vm.entries != nil })
        #expect(vm.entries?.map(\.id) == [shown.id!])
        #expect(vm.entries?.first?.title == "Alpha")
        #expect(vm.entries?.first?.count == 1)
        #expect(vm.activity == [])
        #expect(!vm.isEmpty)
    }

    @Test
    func observeExcludesHiddenFromActivity() async throws {
        let client = try DatabaseClient(inMemory: ())
        let shown = try await client.writer.write { db in
            let source = try Seed.source(in: db)
            let shown = try Self.updated("Alpha", published: Self.added.addingTimeInterval(86_400), source: source, in: db)
            let hidden = try Self.updated("Beta", published: Self.added.addingTimeInterval(86_400), source: source, in: db)
            var secret = CollectionRecord(name: "Secret", activityVisibility: .hidden)
            try secret.insert(db)
            try Seed.member(hidden, of: secret, in: db)
            return shown
        }
        let vm = model(client)

        vm.observe()

        #expect(await eventually { vm.entries != nil })
        #expect(vm.entries?.map(\.id) == [shown.id!])
    }

    @Test
    func observeNeedsReadableSource() async throws {
        let client = try DatabaseClient(inMemory: ())
        _ = try await client.writer.write { db in
            try Self.updated("Alpha", published: Self.added.addingTimeInterval(86_400), source: try Seed.source(in: db), in: db)
        }
        let vm = model(client, sources: [])

        vm.observe()

        #expect(await eventually { vm.entries != nil })
        #expect(vm.isEmpty)
    }

    @Test
    func observeActivity() async throws {
        let client = try DatabaseClient(inMemory: ())
        let now = Date.now
        _ = try await client.writer.write { db in
            try Self.updated("Alpha", published: now, source: try Seed.source(in: db), in: db)
        }
        let vm = model(client)

        vm.observe()

        #expect(await eventually { vm.activity?.isEmpty == false })
        #expect(vm.activity?.count == 1)
    }

    @Test
    func loadQueue() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (covered, bare, hidden) = try await client.writer.write { db in
            let covered = try Seed.series(title: "Alpha", in: db)
            var cover = CoverRecord(id: nil, seriesId: covered.id!, metadataId: nil, url: Seed.url, path: nil)
            try cover.insert(db)
            let bare = try Seed.series(title: "Beta", in: db)
            let hidden = try Seed.series(title: "Gamma", in: db)
            var secret = CollectionRecord(name: "Secret", hideFromHome: true)
            try secret.insert(db)
            try Seed.member(hidden, of: secret, in: db)
            return (covered, bare, hidden)
        }
        let vm = model(client)

        await vm.loadQueue()

        #expect(vm.queueCovers == [covered.id!.rawValue: Seed.url])
        #expect(vm.queueCovers[bare.id!.rawValue] == nil)
        #expect(vm.queueConcealed.series == [hidden.id!.rawValue])
    }
}
