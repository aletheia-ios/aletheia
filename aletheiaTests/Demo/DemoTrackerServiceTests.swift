//
//  DemoTrackerServiceTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 20/10/2026.
//

import Foundation
import GRDB
import Testing
@testable import aletheia

@Suite("DemoTrackerService")
struct DemoTrackerServiceTests {
    private static func service() async throws -> DemoTrackerService {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let series = try Seed.series(in: db)
            var link = SeriesTrackerRecord(
                seriesId: series.id!, tracker: .anilist, remoteId: 42,
                remoteTitle: "Potion Witch", remoteStatus: .reading, remoteProgress: 12,
                totalChapters: 40)
            try link.insert(db)
        }
        return DemoTrackerService(tracker: .anilist, database: client)
    }

    @Test
    func entry() async throws {
        let entry = try await Self.service().entry(remoteId: 42, token: "demo")

        #expect(entry.title == "Potion Witch")
        #expect(entry.status == .reading)
        #expect(entry.progress == 12)
        #expect(entry.isListed)
    }

    @Test
    func unlisted() async throws {
        #expect(try await Self.service().entry(remoteId: 7, token: "demo").isListed == false)
    }

    @Test
    func save() async throws {
        let service = try await Self.service()

        let saved = try await service.save(
            TrackerUpdate(remoteId: 42, progress: 15, status: .completed), token: "demo")

        #expect(saved.progress == 15)
        #expect(saved.status == .completed)
        #expect(try await service.entry(remoteId: 42, token: "demo").progress == 12)
    }

    @Test
    func list() async throws {
        let list = try await Self.service().list(token: "demo")

        #expect(list.map(\.status) == ["CURRENT"])
    }

    @Test
    func search() async throws {
        let service = try await Self.service()

        #expect(try await service.search("potion", adult: false, token: "demo").map(\.id) == [42])
        #expect(try await service.search("nothing", adult: false, token: "demo").isEmpty)
    }

    @Test
    func metadata() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let series = try Seed.series(in: db)
            var link = SeriesTrackerRecord(
                seriesId: series.id!, tracker: .anilist, remoteId: 42, remoteTitle: "Potion Witch")
            try link.insert(db)
            var row = MetadataRecord(
                seriesId: series.id!, trackerId: link.id,
                supplier: MetadataRecord.supplier(tracker: .anilist),
                synopsis: "A witch brews potions.", classification: .Safe, publication: .Ongoing)
            try row.insert(db)
            var cover = CoverRecord(
                id: nil, seriesId: series.id!, metadataId: row.id,
                url: URL(string: "https://img.test/cover.png")!, path: nil)
            try cover.insert(db)
        }
        let service = DemoTrackerService(tracker: .anilist, database: client)

        let entry = try await service.entry(remoteId: 42, token: "demo")

        #expect(entry.cover == URL(string: "https://img.test/cover.png"))
        #expect(entry.synopsis == "A witch brews potions.")
    }

    @Test
    func seriesCoverFallback() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            var series = try Seed.series(in: db)
            var link = SeriesTrackerRecord(
                seriesId: series.id!, tracker: .anilist, remoteId: 42, remoteTitle: "Potion Witch")
            try link.insert(db)
            _ = try CoverRecord.findOrCreate(
                CoverRecord(
                    id: nil, seriesId: series.id!, metadataId: nil,
                    url: URL(string: "https://img.test/first.png")!, path: nil), in: db)
            let preferred = try CoverRecord.findOrCreate(
                CoverRecord(
                    id: nil, seriesId: series.id!, metadataId: nil,
                    url: URL(string: "https://img.test/shown.png")!, path: nil), in: db)
            series.preferredCoverId = preferred.id
            try series.update(db)
        }
        let service = DemoTrackerService(tracker: .anilist, database: client)

        let entry = try await service.entry(remoteId: 42, token: "demo")

        #expect(entry.cover == URL(string: "https://img.test/shown.png"))
    }

    @Test(arguments: Tracker.allCases, Status.allCases)
    func roundTrip(tracker: Tracker, status: Status) {
        #expect(Status(raw: status.raw(for: tracker), for: tracker) == status)
    }

    @Test
    func viewer() async throws {
        let viewer = try await Self.service().viewer(token: "demo")

        #expect(viewer.name == DemoTrackerService.username)
        #expect(viewer.stats?.series == 1)
    }
}
