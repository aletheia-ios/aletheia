//
//  PanelBookmarksViewModelTests.swift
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
@Suite("PanelBookmarksViewModel")
struct PanelBookmarksViewModelTests {

    private func model(_ client: DatabaseClient) -> PanelBookmarksViewModel {
        let registry = Seed.registry(client)
        return PanelBookmarksViewModel(
            database: client,
            assets: Compositor.Assets(database: client, registry: registry, network: NetworkService()))
    }

    private func eventually(_ condition: () throws -> Bool) async rethrows -> Bool {
        for _ in 0..<200 {
            if try condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return try condition()
    }

    private nonisolated static func panel(
        _ series: SeriesRecord.ID, number: Double, created: TimeInterval, in db: Database
    ) throws -> PanelBookmarkRecord {
        var panel = PanelBookmarkRecord(
            seriesId: series, seriesTitle: "Alpha", chapterNumber: number, chapterTitle: "",
            index: 0, path: "", createdDate: Date(timeIntervalSince1970: created))
        try panel.insert(db)
        return panel
    }

    private func stored(_ client: DatabaseClient) throws -> [PanelBookmarkRecord] {
        try client.reader.read { db in try PanelBookmarkRecord.fetchAll(db) }
    }

    @Test
    func observe() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (older, newer) = try await client.writer.write { db in
            let series = try Seed.series(in: db)
            return (
                try Self.panel(series.id!, number: 1, created: 100, in: db),
                try Self.panel(series.id!, number: 2, created: 200, in: db)
            )
        }
        let vm = model(client)

        vm.observe()

        #expect(await eventually { vm.bookmarks.count == 2 })
        #expect(vm.bookmarks.map(\.id) == [newer.id, older.id])
        #expect(!vm.isLoading)
        #expect(vm.failure == nil)
    }

    @Test
    func resolveContext() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, chapter, panel) = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let origin = try Seed.origin(series: series, source: Seed.source(in: db), in: db)
            let chapter = try Seed.chapter(3, origin: origin, in: db)
            try Seed.chapter(4, origin: origin, in: db)
            return (series, chapter, try Self.panel(series.id!, number: 3, created: 100, in: db))
        }
        let vm = model(client)

        let context = await vm.resolveContext(for: panel)

        #expect(context.chapterId == chapter.id)
        #expect(context.series?.id == series.id)
        #expect(context.series?.title == "Alpha")
    }

    @Test
    func resolveContextMissing() async throws {
        let client = try DatabaseClient(inMemory: ())
        let panel = try await client.writer.write { db in
            try Self.panel(SeriesRecord.ID(rawValue: 999), number: 1, created: 100, in: db)
        }
        let vm = model(client)

        let context = await vm.resolveContext(for: panel)

        #expect(context.chapterId == nil)
        #expect(context.series == nil)
    }

    @Test
    func setNote() async throws {
        let client = try DatabaseClient(inMemory: ())
        let panel = try await client.writer.write { db in
            try Self.panel(try Seed.series(in: db).id!, number: 1, created: 100, in: db)
        }
        let vm = model(client)
        let id = try #require(panel.id)

        await vm.setNote("great page", for: id)

        #expect(try stored(client).first?.note == "great page")

        await vm.setNote(nil, for: id)

        #expect(try stored(client).first?.note == nil)
    }

    @Test
    func delete() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (kept, removed) = try await client.writer.write { db in
            let series = try Seed.series(in: db)
            return (
                try Self.panel(series.id!, number: 1, created: 100, in: db),
                try Self.panel(series.id!, number: 2, created: 200, in: db)
            )
        }
        let vm = model(client)

        await vm.delete(removed)

        #expect(try stored(client).map(\.id) == [kept.id])
    }
}
