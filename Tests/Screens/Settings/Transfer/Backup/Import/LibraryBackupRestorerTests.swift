//
//  LibraryBackupRestorerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@MainActor
@Suite("LibraryBackupRestorer")
final class LibraryBackupRestorerTests {
    private let suiteName = "moe.aletheia.tests.\(UUID())"
    private let defaults: UserDefaults
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: "restore-\(UUID())", directoryHint: .isDirectory)
    private let credentials = KeychainStore(service: "moe.aletheia.tests.\(UUID())")
    private let tokens = KeychainStore(service: "moe.aletheia.tests.\(UUID())")

    private nonisolated static let readDate = Date(timeIntervalSince1970: 1_700_000_000)
    private nonisolated static let addedDate = Date(timeIntervalSince1970: 1_600_000_000)
    private static let stamp = Int64(readDate.timeIntervalSince1970)

    init() throws {
        defaults = UserDefaults(suiteName: suiteName)!
        try FileManager.default.createDirectory(
            at: folder.appending(path: "Sources"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: folder.appending(path: "Downloads"), withIntermediateDirectories: true)
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
        credentials.deleteAll()
        tokens.deleteAll()
        try? FileManager.default.removeItem(at: folder)
    }

    private static func export(_ client: DatabaseClient) async throws -> LibraryBackup {
        try LibraryBackupCodec.decode(
            LibraryBackupCodec.encode(await LibraryBackupBuilder.build(database: client)))
    }

    private static func backup(_ seed: @escaping @Sendable (Database) throws -> Void) async throws
        -> LibraryBackup
    {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write(seed)
        return try await export(client)
    }

    private func restore(
        _ backup: LibraryBackup,
        into client: DatabaseClient,
        installed: [Source] = [FakeSource()],
        onProgress: @MainActor (Int, Int) -> Void = { _, _ in }
    ) async -> LibraryBackupRestorer.Summary {
        let registry = Compositor.Registry(sources: installed, database: client)
        let downloads = Compositor.Downloads(
            database: client, registry: registry, store: AssetStore(network: StubNetwork()),
            root: folder.appending(path: "Downloads"), defaults: defaults)
        let persistence = Compositor.Persistence(
            database: client, registry: registry, downloads: downloads,
            credentials: credentials, tokens: tokens, sources: folder.appending(path: "Sources"))
        return await LibraryBackupRestorer.restore(
            backup, database: client, registry: registry, persistence: persistence,
            onProgress: onProgress)
    }

    private nonisolated static func library(in db: Database) throws {
        let source = try Seed.source(in: db)
        let series = try Seed.series(
            title: "Solo Leveling",
            configure: {
                $0.status = .reading
                $0.numbering = .split
                $0.chapterSort = .dateOldest
                $0.orientation = .vertical
                $0.lastReadDate = readDate
                $0.addedDate = addedDate
            }, in: db)
        let origin = try Seed.origin("solo-leveling", series: series, source: source, in: db)
        try Seed.chapter(1, origin: origin, progress: 1, in: db)
        var read = try Seed.chapter(2, origin: origin, progress: 0.5, in: db)
        read.lastReadDate = readDate
        try read.update(db)

        _ = try TagRecord.attach("Action", to: series.id!, in: db)
        let author = try AuthorRecord.findOrCreate(AuthorRecord(id: nil, name: "Chugong"), in: db)
        var credit = SeriesAuthorRecord(seriesId: series.id!, authorId: author.id!)
        try credit.insert(db)

        var reading = try Seed.collection("Reading", in: db)
        reading.hideFromHome = true
        reading.requiresFaceId = true
        reading.description = "Now"
        reading.sort = .title
        reading.sortAscending = true
        reading.order = 2
        reading.activityVisibility = .hidden
        reading.insightsVisibility = .blurred
        reading.hideFromRecommendations = true
        try reading.update(db)
        var later = try Seed.collection("Later", in: db)
        later.skipChapterUpdates = true
        later.order = 5
        try later.update(db)
        try Seed.member(series, of: reading, in: db)

        var link = SeriesTrackerRecord(
            seriesId: series.id!, tracker: .anilist, remoteId: 42, remoteTitle: "Solo Leveling",
            remoteStatus: .reading, remoteProgress: 2, remoteScore: 80)
        try link.insert(db)
        var event = ReadingEventRecord(
            kind: .chapterCompleted, seriesId: series.id!, seriesTitle: "Solo Leveling",
            chapterNumber: 1, occurredDate: readDate)
        try event.insert(db)
        var session = ReadingSessionRecord(
            seriesId: series.id!, seriesTitle: "Solo Leveling", pagesRead: 30, chaptersRead: 1,
            startedDate: readDate, endedDate: readDate.addingTimeInterval(600))
        try session.insert(db)
    }

    private nonisolated static func twoSources(in db: Database) throws {
        let old = try Seed.source("moe.test.old", in: db)
        let new = try Seed.source("moe.test.new", in: db)
        var claim = SourceClaimRecord(slug: "moe.test.old", claimantSlug: "moe.test.new")
        try claim.insert(db)

        let left = try Seed.series(title: "Left", in: db)
        let leftOrigin = try Seed.origin("left", series: left, source: old, in: db)
        try Seed.chapter(1, origin: leftOrigin, progress: 1, in: db)
        let right = try Seed.series(title: "Right", in: db)
        try Seed.origin("right", series: right, source: new, in: db)
    }

    private nonisolated static func mihonSource(in db: Database) throws {
        var mihon = SourceRecord(mihon: 42, name: "Mihon", baseURL: Seed.url, referer: Seed.url)
        try mihon.insert(db)
        let series = try Seed.series(title: "Mihon Series", in: db)
        try Seed.origin("mihon-origin", series: series, source: mihon, in: db)
    }

    @Test
    func seriesState() async throws {
        let backup = try await Self.backup(Self.library)
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(backup, into: client)

        let entry = try #require(try await Self.export(client).series.first)
        #expect(summary.restoredCount == 1)
        #expect(summary.disconnectedCount == 0)
        #expect(summary.failures.isEmpty)
        #expect(summary.missingSources.isEmpty)
        #expect(entry.preferredTitle == "Solo Leveling")
        #expect(entry.status == Status.reading.rawValue)
        #expect(entry.numbering == ChapterNumbering.split.rawValue)
        #expect(entry.chapterSort == ChapterSort.dateOldest.rawValue)
        #expect(entry.orientation == Orientation.vertical.rawValue)
        #expect(entry.lastReadDate == Self.stamp)
        #expect(entry.addedDate == Int64(Self.addedDate.timeIntervalSince1970))
    }

    @Test
    func chapters() async throws {
        let backup = try await Self.backup(Self.library)
        let client = try DatabaseClient(inMemory: ())

        _ = await restore(backup, into: client)

        let origin = try #require(try await Self.export(client).series.first?.origins.first)
        let chapters = origin.chapters.sorted { $0.number < $1.number }
        #expect(origin.sourceSlug == "moe.test.source")
        #expect(origin.seriesSlug == "solo-leveling")
        #expect(chapters.map(\.number) == [1, 2])
        #expect(chapters.map(\.progress) == [1, 0.5])
        #expect(chapters.map(\.hasLastReadDate) == [false, true])
        #expect(chapters.last?.lastReadDate == Self.stamp)
    }

    @Test
    func taxonomy() async throws {
        let backup = try await Self.backup(Self.library)
        let client = try DatabaseClient(inMemory: ())

        _ = await restore(backup, into: client)

        let entry = try #require(try await Self.export(client).series.first)
        #expect(entry.tags == backup.series.first?.tags)
        #expect(entry.tags.isEmpty == false)
        #expect(entry.authors == ["Chugong"])
    }

    @Test
    func collections() async throws {
        let backup = try await Self.backup(Self.library)
        let client = try DatabaseClient(inMemory: ())

        _ = await restore(backup, into: client)

        let collections = try await client.reader.read { db in
            try CollectionRecord.order(CollectionRecord.Columns.name).fetchAll(db)
        }
        let reading = try #require(collections.first { $0.name == "Reading" })
        let later = try #require(collections.first { $0.name == "Later" })
        #expect(collections.map(\.name) == ["Later", "Reading"])
        #expect(try await Self.export(client).series.first?.collections == ["Reading"])
        #expect(reading.hideFromHome)
        #expect(reading.requiresFaceId)
        #expect(reading.description == "Now")
        #expect(reading.sort == .title)
        #expect(reading.sortAscending)
        #expect(reading.order == 2)
        #expect(reading.activityVisibility == .hidden)
        #expect(reading.insightsVisibility == .blurred)
        #expect(reading.hideFromRecommendations)
        #expect(later.skipChapterUpdates)
        #expect(later.order == 5)
        #expect(later.activityVisibility == .unset)
        #expect(later.insightsVisibility == .unset)
        #expect(!later.hideFromRecommendations)
    }

    @Test
    func collectionsBeforeVisibility() async throws {
        var backup = try await Self.backup(Self.library)
        for index in backup.collectionSettings.indices {
            backup.collectionSettings[index].activityVisibility = ""
            backup.collectionSettings[index].insightsVisibility = ""
            backup.collectionSettings[index].hideFromRecommendations = false
        }
        let client = try DatabaseClient(inMemory: ())

        _ = await restore(backup, into: client)

        let reading = try #require(
            try await client.reader.read { db in
                try CollectionRecord.filter(CollectionRecord.Columns.name == "Reading").fetchOne(db)
            })
        #expect(reading.activityVisibility == .unset)
        #expect(reading.insightsVisibility == .unset)
        #expect(!reading.hideFromRecommendations)
    }

    @Test
    func trackersAndHistory() async throws {
        let backup = try await Self.backup(Self.library)
        let client = try DatabaseClient(inMemory: ())

        _ = await restore(backup, into: client)

        let entry = try #require(try await Self.export(client).series.first)
        let link = try #require(entry.trackerLinks.first)
        let session = try #require(entry.readingSessions.first)
        #expect(entry.trackerLinks.count == 1)
        #expect(link.tracker == Tracker.anilist.rawValue)
        #expect(link.remoteID == 42)
        #expect(link.remoteTitle == "Solo Leveling")
        #expect(link.remoteStatus == Status.reading.rawValue)
        #expect(link.remoteProgress == 2)
        #expect(link.remoteScore == 80)
        #expect(link.hasTotalChapters == false)
        #expect(entry.readingEvents.map(\.chapterNumber) == [1])
        #expect(entry.readingEvents.map(\.occurredDate) == [Self.stamp])
        #expect(session.pagesRead == 30)
        #expect(session.chaptersRead == 1)
        #expect(session.startedDate == Self.stamp)
        #expect(session.endedDate == Self.stamp + 600)
    }

    @Test
    func seedsAdded() async throws {
        var backup = try await Self.backup(Self.library)
        backup.series[0].seriesEvents = []
        let client = try DatabaseClient(inMemory: ())

        _ = await restore(backup, into: client)

        let events = try await client.reader.read { try SeriesEventRecord.fetchAll($0) }
        #expect(events.map(\.kind) == [.added])
        #expect(events.map(\.status) == [.reading])
        #expect(events.map(\.occurredDate) == [Self.addedDate])
        #expect(events.map(\.seriesTitle) == ["Solo Leveling"])
    }

    @Test
    func restoresEvents() async throws {
        var backup = try await Self.backup(Self.library)
        let rows: [(String, String, Int64, String)] = [
            ("status", "dropped", 100, "Old Name"), ("added", "dropped", 200, ""),
            ("merged", "reading", 300, ""),
        ]
        backup.series[0].seriesEvents = rows.map { kind, status, date, title in
            var event = LibraryBackup.SeriesEntry.SeriesEvent()
            event.kind = kind
            event.status = status
            event.occurredDate = date
            event.seriesTitle = title
            return event
        }
        let client = try DatabaseClient(inMemory: ())

        _ = await restore(backup, into: client)

        let events = try await client.reader.read {
            try SeriesEventRecord.order(SeriesEventRecord.Columns.id).fetchAll($0)
        }
        #expect(events.map(\.kind) == [.status, .added, .merged])
        #expect(events.map(\.status) == [.dropped, .dropped, .reading])
        #expect(events.map(\.seriesTitle) == ["Old Name", "Solo Leveling", "Solo Leveling"])
        #expect(events.allSatisfy { $0.relatedId == nil })
    }

    @Test
    func notInstalled() async throws {
        let backup = try await Self.backup(Self.library)
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(backup, into: client, installed: [])

        let (source, origin) = try await client.reader.read { db in
            (try SourceRecord.fetchOne(db), try OriginRecord.fetchOne(db))
        }
        let restored = try #require(try await Self.export(client).series.first)
        #expect(summary.restoredCount == 1)
        #expect(summary.failures.isEmpty)
        #expect(summary.missingSources.map(\.slug) == ["moe.test.source"])
        #expect(source?.installed == false)
        #expect(origin?.sourceId == source?.id)
        #expect(restored.origins.first?.chapters.map(\.progress).sorted() == [0.5, 1])
    }

    @Test
    func emptySourceSlug() async throws {
        let backup = try await Self.backup { db in
            let series = try Seed.series(title: "Orphan", in: db)
            let origin = try Seed.origin("orphan", series: series, source: nil, in: db)
            try Seed.chapter(1, origin: origin, progress: 1, in: db)
        }
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(backup, into: client)

        let origins = try await client.reader.read { db in try OriginRecord.fetchAll(db) }
        let entry = try #require(try await Self.export(client).series.first)
        #expect(summary.disconnectedCount == 1)
        #expect(summary.restoredCount == 0)
        #expect(summary.failures.isEmpty)
        #expect(origins.map(\.slug) == ["orphan"])
        #expect(origins.first?.sourceId == nil)
        #expect(entry.preferredTitle == "Orphan")
        #expect(entry.origins.first?.chapters.map(\.progress) == [1])
    }

    @Test
    func primaryPrefersConnected() async throws {
        let backup = try await Self.backup { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(title: "Mixed", in: db)
            let orphan = try Seed.origin("orphan", series: series, source: nil, priority: 0, in: db)
            try Seed.chapter(1, origin: orphan, progress: 1, in: db)
            let connected = try Seed.origin(
                "connected", series: series, source: source, priority: 1, in: db)
            try Seed.chapter(2, origin: connected, in: db)
        }
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(backup, into: client)

        let (seriesCount, origins) = try await client.reader.read { db in
            (
                try SeriesRecord.fetchCount(db),
                try OriginRecord.order(OriginRecord.Columns.slug).fetchAll(db)
            )
        }
        #expect(summary.restoredCount == 1)
        #expect(summary.disconnectedCount == 0)
        #expect(seriesCount == 1)
        #expect(origins.map(\.slug) == ["connected", "orphan"])
        #expect(origins.map { $0.sourceId != nil } == [true, false])
    }

    @Test
    func rankingRestored() async throws {
        let backup = try await Self.backup { db in
            let first = try Seed.source("moe.test.first", in: db)
            let second = try Seed.source("moe.test.second", in: db)
            let series = try Seed.series(title: "Shared", in: db)
            let a = try Seed.origin("a", series: series, source: first, priority: 0, in: db)
            let b = try Seed.origin("b", series: series, source: second, priority: 1, in: db)
            try Seed.chapter(1, origin: a, progress: 1, in: db)
            try Seed.chapter(1, origin: b, language: .japanese, in: db)
            try Seed.chapter(2, origin: b, in: db)
            try Seed.chapter(2.5, origin: a, in: db)
        }
        let client = try DatabaseClient(inMemory: ())

        _ = await restore(
            backup, into: client,
            installed: [FakeSource(slug: "moe.test.first"), FakeSource(slug: "moe.test.second")])

        let (ranked, mismatches) = try await client.reader.read { db in
            (try ChapterRankRecord.fetchCount(db), try BestChapterOracle.mismatches(in: db))
        }
        #expect(ranked == 4)
        #expect(mismatches.isEmpty)
    }

    @Test
    func missingSources() async throws {
        let backup = try await Self.backup(Self.twoSources)
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(
            backup, into: client, installed: [FakeSource(slug: "moe.test.new")])

        let sources = try await client.reader.read { db in
            try SourceRecord.order(SourceRecord.Columns.slug).fetchAll(db)
        }
        #expect(summary.missingSources.map(\.slug) == ["moe.test.old"])
        #expect(sources.map(\.slug) == ["moe.test.new", "moe.test.old"])
        #expect(sources.map(\.installed) == [true, false])
        #expect(summary.restoredCount == 2)
    }

    @Test
    func sourceIdentityRestored() async throws {
        let backup = try await Self.backup(Self.mihonSource)
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(backup, into: client, installed: [])

        let source = try #require(try await client.reader.read { try SourceRecord.fetchOne($0) })
        #expect(source.slug == "mihon-42")
        #expect(source.ecosystem == SourceEcosystemID.mihon)
        #expect(source.externalId == 42)
        #expect(source.hash == "")
        #expect(source.installed == false)
        #expect(summary.failures.isEmpty)
    }

    @Test
    func nativeSourceRestored() async throws {
        let backup = try await Self.backup(Self.library)
        #expect(backup.sources.first?.ecosystem == "aletheia")
        let client = try DatabaseClient(inMemory: ())

        _ = await restore(backup, into: client, installed: [])

        let source = try #require(try await client.reader.read { try SourceRecord.fetchOne($0) })
        #expect(source.slug == "moe.test.source")
        #expect(source.ecosystem == SourceEcosystemID.aletheia)
        #expect(source.externalId == nil)
    }

    @Test
    func legacySourceRestoredNative() async throws {
        var backup = try await Self.backup(Self.mihonSource)
        for index in backup.sources.indices {
            backup.sources[index].clearEcosystem()
            backup.sources[index].clearExternalID()
        }
        let client = try DatabaseClient(inMemory: ())

        _ = await restore(backup, into: client, installed: [])

        let source = try #require(try await client.reader.read { try SourceRecord.fetchOne($0) })
        #expect(source.slug == "mihon-42")
        #expect(source.ecosystem == SourceEcosystemID.aletheia)
        #expect(source.externalId == nil)
    }

    @Test
    func mihonSourceWithoutIDSkipped() async throws {
        var backup = try await Self.backup(Self.mihonSource)
        for index in backup.sources.indices {
            backup.sources[index].clearExternalID()
        }
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(backup, into: client, installed: [])

        let sources = try await client.reader.read { try SourceRecord.fetchAll($0) }
        let origins = try await client.reader.read { try OriginRecord.fetchAll($0) }
        #expect(sources.isEmpty)
        #expect(summary.disconnectedCount == 1)
        #expect(summary.restoredCount == 0)
        #expect(origins.count == 1)
        #expect(origins.first?.sourceId == nil)
    }

    @Test
    func mismatchedMihonSlugRestored() async throws {
        var backup = try await Self.backup(Self.mihonSource)
        for index in backup.sources.indices {
            backup.sources[index].slug = "mihon-7"
        }
        for seriesIndex in backup.series.indices {
            for originIndex in backup.series[seriesIndex].origins.indices
            where backup.series[seriesIndex].origins[originIndex].sourceSlug == "mihon-42" {
                backup.series[seriesIndex].origins[originIndex].sourceSlug = "mihon-7"
            }
        }
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(backup, into: client, installed: [])

        let sources = try await client.reader.read { try SourceRecord.fetchAll($0) }
        let origins = try await client.reader.read { try OriginRecord.fetchAll($0) }
        let source = try #require(sources.first)
        #expect(sources.count == 1)
        #expect(source.slug == "mihon-42")
        #expect(source.externalId == 42)
        #expect(source.ecosystem == SourceEcosystemID.mihon)
        #expect(summary.restoredCount == 1)
        #expect(summary.disconnectedCount == 0)
        #expect(summary.failures.isEmpty)
        #expect(origins.count == 1)
        #expect(origins.first?.sourceId == source.id)
    }

    @Test
    func mismatchedMihonSlugMatchesExisting() async throws {
        var backup = try await Self.backup(Self.mihonSource)
        for index in backup.sources.indices {
            backup.sources[index].slug = "mihon-7"
        }
        for seriesIndex in backup.series.indices {
            for originIndex in backup.series[seriesIndex].origins.indices
            where backup.series[seriesIndex].origins[originIndex].sourceSlug == "mihon-42" {
                backup.series[seriesIndex].origins[originIndex].sourceSlug = "mihon-7"
            }
        }
        var named = backup.sources[0]
        named.slug = "mihon-42"
        backup.sources.insert(named, at: 0)
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(backup, into: client, installed: [])

        let sources = try await client.reader.read { try SourceRecord.fetchAll($0) }
        let origins = try await client.reader.read { try OriginRecord.fetchAll($0) }
        let source = try #require(sources.first)
        #expect(sources.count == 1)
        #expect(source.slug == "mihon-42")
        #expect(summary.restoredCount == 1)
        #expect(summary.failures.isEmpty)
        #expect(origins.count == 1)
        #expect(origins.first?.sourceId == source.id)
    }

    @Test
    func claims() async throws {
        let backup = try await Self.backup(Self.twoSources)
        let client = try DatabaseClient(inMemory: ())

        _ = await restore(backup, into: client, installed: [FakeSource(slug: "moe.test.new")])

        let successors = try await client.reader.read { db in
            try SourceClaimRecord.successors(in: db)
        }
        #expect(successors == ["moe.test.old": "moe.test.new"])
    }

    @Test
    func reservedCollections() async throws {
        var backup = try await Self.backup(Self.library)
        backup.series[0].collections.append("All")
        var reserved = LibraryBackup.CollectionSettings()
        reserved.name = " Uncategorised "
        backup.collectionSettings.append(reserved)
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(backup, into: client)

        let names = try await client.reader.read { db in
            try CollectionRecord.order(CollectionRecord.Columns.name).fetchAll(db).map(\.name)
        }
        #expect(summary.failures.isEmpty)
        #expect(names == ["Later", "Reading"])
    }

    @Test
    func failure() async throws {
        var backup = try await Self.backup { db in
            let source = try Seed.source(in: db)
            let kept = try Seed.series(title: "Kept", in: db)
            try Seed.chapter(
                1, origin: Seed.origin("kept", series: kept, source: source, in: db), in: db)
            let broken = try Seed.series(title: "Broken", in: db)
            try Seed.chapter(
                1, origin: Seed.origin("broken", series: broken, source: nil, in: db), in: db)
        }
        let index = try #require(backup.series.firstIndex { $0.preferredTitle == "Broken" })
        backup.series[index].origins[0].chapters.append(backup.series[index].origins[0].chapters[0])
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(backup, into: client)

        let titles = try await Self.export(client).series.map(\.preferredTitle)
        #expect(summary.failures.map(\.title) == ["Broken"])
        #expect(summary.restoredCount == 1)
        #expect(titles == ["Kept"])
    }

    @Test
    func connectedFailureLeavesNothing() async throws {
        var backup = try await Self.backup { db in
            let source = try Seed.source(in: db)
            let broken = try Seed.series(title: "Broken", in: db)
            try Seed.chapter(
                1, origin: Seed.origin("broken", series: broken, source: source, in: db), in: db)
        }
        backup.series[0].origins[0].chapters.append(backup.series[0].origins[0].chapters[0])
        let client = try DatabaseClient(inMemory: ())

        let summary = await restore(backup, into: client)

        let titles = try await Self.export(client).series.map(\.preferredTitle)
        #expect(summary.failures.map(\.title) == ["Broken"])
        #expect(titles.isEmpty)
    }

    @Test
    func progress() async throws {
        let backup = try await Self.backup(Self.twoSources)
        let client = try DatabaseClient(inMemory: ())
        var calls: [[Int]] = []

        _ = await restore(backup, into: client, onProgress: { calls.append([$0, $1]) })

        #expect(calls == [[0, 2], [1, 2]])
    }

    @Test
    func wipesFirst() async throws {
        let backup = try await Self.backup(Self.library)
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let stale = try Seed.series(title: "Stale", in: db)
            try Seed.member(stale, of: Seed.collection("Old", in: db), in: db)
        }
        try credentials.save("secret", account: "moe.test.source")
        try tokens.save("token", account: "anilist")

        _ = await restore(backup, into: client)

        let names = try await client.reader.read { db in
            try CollectionRecord.fetchAll(db).map(\.name).sorted()
        }
        #expect(try await Self.export(client).series.map(\.preferredTitle) == ["Solo Leveling"])
        #expect(names == ["Later", "Reading"])
        #expect(try credentials.load(String.self, account: "moe.test.source") == nil)
        #expect(try tokens.load(String.self, account: "anilist") == nil)
    }
}
