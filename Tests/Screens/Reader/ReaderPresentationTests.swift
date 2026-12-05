//
//  ReaderPresentationTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@MainActor
@Suite("ReaderPresentation.Note", .timeLimit(.minutes(1)))
struct ReaderPresentationTests {

    private nonisolated static func panel(in db: Database) throws -> PanelBookmarkRecord {
        let series = try Seed.series(in: db)
        var panel = PanelBookmarkRecord(
            seriesId: series.id!, seriesTitle: "Alpha", chapterNumber: 1, chapterTitle: "",
            index: 0, path: "", createdDate: Date(timeIntervalSince1970: 100))
        try panel.insert(db)
        return panel
    }

    private func stored(_ client: DatabaseClient) throws -> [PanelBookmarkRecord] {
        try client.reader.read { db in try PanelBookmarkRecord.fetchAll(db) }
    }

    private func model(_ client: DatabaseClient, seriesId: SeriesRecord.ID, defaults: UserDefaults)
        -> ReaderViewModel
    {
        let registry = Seed.registry(client)
        return ReaderViewModel(
            seriesId: seriesId,
            chapterId: ChapterRecord.ID(rawValue: 1),
            database: client,
            registry: registry,
            trackers: Compositor.Trackers(
                database: client,
                authority: TrackerAuthority(
                    network: NetworkService(), services: [:],
                    keychain: KeychainStore(service: "moe.aletheia.tests.\(UUID())")),
                services: [:]),
            assets: Compositor.Assets(
                database: client, registry: registry, network: NetworkService()),
            settings: ReaderSettings(defaults: defaults)
        )
    }

    @Test
    func saveNoteStoresTypedText() async throws {
        let suite = "moe.aletheia.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let client = try DatabaseClient(inMemory: ())
        let panel = try await client.writer.write { db in try Self.panel(in: db) }
        let id = try #require(panel.id)
        let presentation = ReaderPresentation()
        presentation.notingBookmark = id
        presentation.panelNote = "  great page \n"

        let task = presentation.saveNote(
            to: model(client, seriesId: panel.seriesId, defaults: defaults))

        #expect(presentation.notingBookmark == nil)
        #expect(presentation.panelNote == "")
        await task?.value
        #expect(try stored(client).first?.note == "great page")
    }

    @Test
    func saveBlankNoteStoresNothing() async throws {
        let suite = "moe.aletheia.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let client = try DatabaseClient(inMemory: ())
        let panel = try await client.writer.write { db in try Self.panel(in: db) }
        let id = try #require(panel.id)
        let presentation = ReaderPresentation()
        presentation.notingBookmark = id
        presentation.panelNote = "   "

        let task = presentation.saveNote(
            to: model(client, seriesId: panel.seriesId, defaults: defaults))

        await task?.value
        #expect(try stored(client).first?.note == nil)
    }

    @Test
    func saveWithoutBookmarkDoesNothing() async throws {
        let suite = "moe.aletheia.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let client = try DatabaseClient(inMemory: ())
        let panel = try await client.writer.write { db in try Self.panel(in: db) }
        let presentation = ReaderPresentation()
        presentation.panelNote = "great page"

        let task = presentation.saveNote(
            to: model(client, seriesId: panel.seriesId, defaults: defaults))

        #expect(task == nil)
        #expect(try stored(client).first?.note == nil)
    }

    @Test
    func saveWithoutModelClearsNote() async throws {
        let client = try DatabaseClient(inMemory: ())
        let panel = try await client.writer.write { db in try Self.panel(in: db) }
        let presentation = ReaderPresentation()
        presentation.notingBookmark = try #require(panel.id)
        presentation.panelNote = "great page"

        let task = presentation.saveNote(to: nil)

        #expect(task == nil)
        #expect(presentation.notingBookmark == nil)
        #expect(presentation.panelNote == "")
        #expect(try stored(client).first?.note == nil)
    }
}
