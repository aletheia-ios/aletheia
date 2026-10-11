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

    private func model(_ client: DatabaseClient, seriesId: SeriesRecord.ID? = nil) -> PanelBookmarksViewModel {
        let registry = Seed.registry(client)
        return PanelBookmarksViewModel(
            database: client,
            assets: Compositor.Assets(database: client, registry: registry, network: NetworkService()),
            seriesId: seriesId)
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
    func observeScoped() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (alpha, kept) = try await client.writer.write { db in
            let alpha = try Seed.series(in: db)
            let beta = try Seed.series(in: db)
            let kept = try Self.panel(alpha.id!, number: 1, created: 100, in: db)
            _ = try Self.panel(beta.id!, number: 1, created: 200, in: db)
            return (alpha, kept)
        }
        let vm = model(client, seriesId: alpha.id)

        vm.observe()

        #expect(await eventually { !vm.isLoading })
        #expect(vm.bookmarks.map(\.id) == [kept.id])
    }

    private nonisolated static func collection(
        _ visibility: Visibility, holding series: SeriesRecord, in db: Database
    ) throws {
        var collection = try Seed.collection(visibility.rawValue, in: db)
        collection.activityVisibility = visibility
        try collection.update(db)
        try Seed.member(series, of: collection, in: db)
    }

    @Test
    func observeVisibility() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (plain, blurred) = try await client.writer.write { db in
            let plain = try Seed.series(in: db)
            let blurred = try Seed.series(in: db)
            let hidden = try Seed.series(in: db)
            try Self.collection(.blurred, holding: blurred, in: db)
            try Self.collection(.hidden, holding: hidden, in: db)
            let kept = try Self.panel(plain.id!, number: 1, created: 300, in: db)
            let veiled = try Self.panel(blurred.id!, number: 1, created: 200, in: db)
            _ = try Self.panel(hidden.id!, number: 1, created: 100, in: db)
            return (kept, veiled)
        }
        let vm = model(client)

        vm.observe()

        #expect(await eventually { !vm.isLoading })
        #expect(vm.bookmarks.map(\.id) == [plain.id, blurred.id])
        #expect(!vm.isBlurred(plain))
        #expect(vm.isBlurred(blurred))
    }

    @Test
    func observeScopedIgnoresVisibility() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (hidden, panel) = try await client.writer.write { db in
            let hidden = try Seed.series(in: db)
            try Self.collection(.hidden, holding: hidden, in: db)
            return (hidden, try Self.panel(hidden.id!, number: 1, created: 100, in: db))
        }
        let vm = model(client, seriesId: hidden.id)

        vm.observe()

        #expect(await eventually { !vm.isLoading })
        #expect(vm.bookmarks.map(\.id) == [panel.id])
        #expect(!vm.isBlurred(panel))
    }

    @Test
    func columns() throws {
        let panels = (1...4).map { number in
            PanelBookmarkRecord(
                seriesId: SeriesRecord.ID(rawValue: 1), seriesTitle: "Alpha", chapterNumber: Double(number),
                chapterTitle: "", index: 0, path: "")
        }
        let aspects: [Double: CGFloat] = [1: 0.5, 2: 2, 3: 2, 4: 2]

        let columns = PanelBookmarksViewModel.columns(panels, count: 2) { aspects[$0.chapterNumber] ?? 1 }

        #expect(columns.map { $0.map(\.chapterNumber) } == [[1], [2, 3, 4]])
    }

    @Test
    func columnsBalance() throws {
        let panels = (1...4).map { number in
            PanelBookmarkRecord(
                seriesId: SeriesRecord.ID(rawValue: 1), seriesTitle: "Alpha", chapterNumber: Double(number),
                chapterTitle: "", index: 0, path: "")
        }
        let aspects: [Double: CGFloat] = [1: 1, 2: 1, 3: 0.5, 4: 1]

        let columns = PanelBookmarksViewModel.columns(panels, count: 2) { aspects[$0.chapterNumber] ?? 1 }

        #expect(columns.map { $0.map(\.chapterNumber) } == [[1, 3], [2, 4]])
    }

    @Test
    func columnsNearTie() throws {
        let panels = (1...3).map { number in
            PanelBookmarkRecord(
                seriesId: SeriesRecord.ID(rawValue: 1), seriesTitle: "Alpha", chapterNumber: Double(number),
                chapterTitle: "", index: 0, path: "")
        }
        let aspects: [Double: CGFloat] = [1: 0.709, 2: 0.711, 3: 0.71]

        let columns = PanelBookmarksViewModel.columns(panels, count: 2) { aspects[$0.chapterNumber] ?? 1 }

        #expect(columns.map { $0.map(\.chapterNumber) } == [[1, 3], [2]])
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
