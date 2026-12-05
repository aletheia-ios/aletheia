//
//  ReaderViewModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("ReaderViewModel")
struct ReaderViewModelTests {

    private struct Library {
        let series: SeriesRecord
        let first: OriginRecord
        let second: OriginRecord
        let chapters: [String: ChapterRecord]
    }

    private func library(in client: DatabaseClient) throws -> Library {
        try client.writer.write { db in
            let series = try Seed.series(in: db)
            let first = try Seed.origin(
                "first", series: series, source: Seed.source("moe.test.a", in: db), in: db)
            let second = try Seed.origin(
                "second", series: series, source: Seed.source("moe.test.b", in: db), priority: 1,
                in: db)
            return Library(
                series: series, first: first, second: second,
                chapters: [
                    "1a": try Seed.chapter(1, origin: first, progress: 0.5, in: db),
                    "1b": try Seed.chapter(1, origin: second, scanlator: "Other", in: db),
                    "2b": try Seed.chapter(2, origin: second, scanlator: "Other", in: db),
                    "3a": try Seed.chapter(3, origin: first, in: db),
                ])
        }
    }

    private func stored(
        _ id: Int64, number: Double, source: String? = "A", scanlator: String = "Group",
        language: LanguageCode = .english
    ) -> ReaderQueries.StoredChapter {
        ReaderQueries.StoredChapter(
            id: id, number: number, title: "", progress: 0, language: language,
            scanlator: scanlator,
            sourceSlug: source, sourceName: source)
    }

    private func link(
        progress: Int = 0, pending: Int? = nil, error: String? = nil
    ) -> SeriesTrackerRecord {
        var link = SeriesTrackerRecord(
            seriesId: SeriesRecord.ID(rawValue: 1), tracker: .anilist, remoteId: 1, remoteTitle: "",
            remoteProgress: progress)
        link.pendingProgress = pending
        link.syncError = error
        return link
    }

    @Test
    func chapters() throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try library(in: client)

        let chapters = try client.reader.read { db in
            try ReaderQueries.chapters(for: library.series.id!, in: db)
        }

        #expect(chapters.map(\.number) == [1, 2, 3])
        #expect(
            chapters.map(\.id) == [
                library.chapters["1a"]!.id!.rawValue, library.chapters["2b"]!.id!.rawValue,
                library.chapters["3a"]!.id!.rawValue,
            ])
        #expect(chapters.map(\.sourceSlug) == ["moe.test.a", "moe.test.b", "moe.test.a"])
        #expect(chapters.map(\.scanlator) == ["Group", "Other", "Group"])
        #expect(chapters[0].progress == 0.5)
    }

    @Test
    func disabledSource() throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try library(in: client)
        try client.writer.write { db in
            _ = try SourceRecord.filter(SourceRecord.Columns.slug == "moe.test.a")
                .updateAll(db, SourceRecord.Columns.disabled.set(to: true))
        }

        let chapters = try client.reader.read { db in
            try ReaderQueries.chapters(for: library.series.id!, in: db)
        }

        #expect(chapters.map(\.number) == [1, 2])
        #expect(chapters.allSatisfy { $0.sourceSlug == "moe.test.b" })
    }

    @Test
    func downloadedSurvives() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(
                series: series, source: Seed.source(disabled: true, in: db), in: db)
            try Seed.chapter(1, origin: origin, path: "chapters/1", in: db)
            try Seed.chapter(2, origin: origin, in: db)
            return series
        }

        let chapters = try client.reader.read { db in
            try ReaderQueries.chapters(for: series.id!, in: db)
        }

        #expect(chapters.map(\.number) == [1])
    }

    @Test
    func hiddenNumbering() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(configure: { $0.numbering = .whole }, in: db)
            let origin = try Seed.origin(series: series, source: Seed.source(in: db), in: db)
            try Seed.chapter(1, origin: origin, in: db)
            try Seed.chapter(1.5, origin: origin, in: db)
            try Seed.chapter(2, origin: origin, in: db)
            return series
        }

        let chapters = try client.reader.read { db in
            try ReaderQueries.chapters(for: series.id!, in: db)
        }

        #expect(chapters.map(\.number) == [1, 2])
    }

    @Test
    func resolveListed() throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try library(in: client)
        let tapped = library.chapters["1a"]!.id!

        let opening = try client.reader.read { db in
            try ReaderQueries.resolve(
                tapped, among: ReaderQueries.chapters(for: library.series.id!, in: db), in: db)
        }

        #expect(opening == tapped.rawValue)
    }

    @Test
    func resolveByNumber() throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try library(in: client)

        let opening = try client.reader.read { db in
            try ReaderQueries.resolve(
                library.chapters["1b"]!.id!,
                among: ReaderQueries.chapters(for: library.series.id!, in: db), in: db)
        }

        #expect(opening == library.chapters["1a"]!.id!.rawValue)
    }

    @Test
    func resolveGone() throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try library(in: client)

        let opening = try client.reader.read { db in
            try ReaderQueries.resolve(
                ChapterRecord.ID(rawValue: 9_999),
                among: ReaderQueries.chapters(for: library.series.id!, in: db),
                in: db)
        }

        #expect(opening == 9_999)
    }

    @Test
    func boundariesQuiet() {
        let boundaries = ReaderQueries.boundaries(across: [
            stored(1, number: 1), stored(2, number: 2),
        ])

        #expect(boundaries.isEmpty)
    }

    @Test
    func boundariesContinuity() {
        let chapters = [
            stored(1, number: 1),
            stored(2, number: 2, source: "B", scanlator: "Other", language: .japanese),
        ]

        let boundaries = ReaderQueries.boundaries(across: chapters)

        #expect(boundaries.keys.sorted() == [1])
        #expect(boundaries[1]?.continuity?.source == "B")
        #expect(boundaries[1]?.continuity?.scanlator == "Other")
        #expect(boundaries[1]?.continuity?.language == "ja")
        #expect(boundaries[1]?.gap == nil)
    }

    @Test
    func boundariesScanlatorOnly() {
        let boundaries = ReaderQueries.boundaries(
            across: [stored(1, number: 1), stored(2, number: 2, scanlator: "Other")])

        #expect(boundaries[1]?.continuity == ReaderSeparatorModel.Continuity(scanlator: "Other"))
    }

    @Test
    func boundariesGap() {
        let boundaries = ReaderQueries.boundaries(
            across: [stored(1, number: 1), stored(2, number: 4), stored(3, number: 5)])

        #expect(boundaries.keys.sorted() == [1])
        #expect(boundaries[1]?.continuity == nil)
        #expect(boundaries[1]?.gap == ReaderSeparatorModel.Gap(from: 2, to: 3, count: 2))
    }

    @Test
    func boundariesSingle() {
        let boundaries = ReaderQueries.boundaries(across: [stored(1, number: 1)])

        #expect(boundaries.isEmpty)
    }

    @Test
    func slotRows() throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try library(in: client)

        let rows = try client.reader.read { db in
            try ReaderQueries.slotRows(for: library.series.id!, in: db)
        }

        #expect(rows.map(\.number) == [1, 1, 2, 3])
        #expect(rows.map(\.originSlug) == ["first", "second", "second", "first"])
        #expect(rows.map(\.sourceName) == ["moe.test.a", "moe.test.b", "moe.test.b", "moe.test.a"])
    }

    @Test
    func slotRowsGrouped() throws {
        let client = try DatabaseClient(inMemory: ())
        let library = try library(in: client)
        let rows = try client.reader.read { db in
            try ReaderQueries.slotRows(for: library.series.id!, in: db)
        }

        let slots = ChapterSlot.group(rows) { _ in nil }

        #expect(slots.map(\.number) == [1, 2, 3])
        #expect(
            slots[0].options.map(\.id) == [
                library.chapters["1a"]!.id!, library.chapters["1b"]!.id!,
            ])
        #expect(slots[0].progress == 0.5)
    }

    @Test
    func completableMissing() throws {
        let client = try DatabaseClient(inMemory: ())

        let completable = try client.reader.read { db in try ReaderQueries.completable(nil, in: db)
        }

        #expect(!completable)
    }

    private func completable(
        status: Status = .reading,
        primary: Publication?,
        preferred: Publication? = nil,
        primaryDisabled: Bool = false,
        fallback: Publication? = nil
    ) throws -> Bool {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            var series = try Seed.series(configure: { $0.status = status }, in: db)
            let origin = try Seed.origin(
                "primary", series: series,
                source: Seed.source("moe.test.a", disabled: primaryDisabled, in: db), in: db)
            if let primary {
                var metadata = MetadataRecord(
                    seriesId: series.id!, originId: origin.id, supplier: "primary", synopsis: "",
                    classification: .Unknown, publication: primary)
                try metadata.insert(db)
            }
            if let fallback {
                let other = try Seed.origin(
                    "fallback", series: series, source: Seed.source("moe.test.b", in: db),
                    priority: 1, in: db)
                var metadata = MetadataRecord(
                    seriesId: series.id!, originId: other.id, supplier: "fallback", synopsis: "",
                    classification: .Unknown, publication: fallback)
                try metadata.insert(db)
            }
            if let preferred {
                var metadata = MetadataRecord(
                    seriesId: series.id!, supplier: "picked", synopsis: "",
                    classification: .Unknown,
                    publication: preferred)
                try metadata.insert(db)
                series.preferredPublicationId = metadata.id
                try series.update(db)
            }
            return series
        }
        return try client.reader.read { db in try ReaderQueries.completable(series, in: db) }
    }

    @Test
    func completablePrimary() throws {
        #expect(try completable(primary: .Completed))
    }

    @Test
    func completableAlready() throws {
        #expect(try !completable(status: .completed, primary: .Completed))
    }

    @Test
    func completableUnknown() throws {
        #expect(try !completable(primary: nil))
    }

    @Test
    func completablePreferred() throws {
        #expect(try completable(primary: .Ongoing, preferred: .Completed))
    }

    @Test
    func completableDeadSource() throws {
        #expect(try !completable(primary: .Completed, primaryDisabled: true, fallback: .Ongoing))
    }

    @Test(arguments: [
        (
            String?("expired"), Int?.none, true,
            ReaderSeparatorModel.Tracker.State.errored("expired")
        ),
        (nil, 5, true, .signedOut),
        (nil, 5, false, .loading),
        (nil, nil, false, .skipped),
    ])
    func initialState(
        error: String?, pending: Int?, stalled: Bool, expected: ReaderSeparatorModel.Tracker.State
    ) {
        let state = ReaderTrackers.initialState(
            of: link(pending: pending, error: error), stalled: stalled)

        #expect(state == expected)
    }

    @Test(arguments: [(44, 44.0, true), (44, 44.5, true), (43, 44.0, false), (45, 44.0, true)])
    func settledState(remote: Int, chapter: Double, tracked: Bool) {
        let state = ReaderTrackers.state(
            of: link(progress: remote), forChapter: chapter, stalled: false)

        #expect(state == (tracked ? .tracked : .skipped))
    }

    @Test
    func settledPrecedence() {
        let queued = link(progress: 50, pending: 51)
        let failed = link(progress: 50, pending: 51, error: "rate limited")

        let states = [
            ReaderTrackers.state(of: queued, forChapter: 10, stalled: false),
            ReaderTrackers.state(of: queued, forChapter: 10, stalled: true),
            ReaderTrackers.state(of: failed, forChapter: 10, stalled: true),
        ]

        #expect(states == [.loading, .signedOut, .errored("rate limited")])
    }
}

@MainActor
@Suite("ReaderViewModel.Progress")
struct ReaderViewModelProgressTests {

    @MainActor
    private struct Reader {
        let model: ReaderViewModel
        let client: DatabaseClient
        let series: SeriesRecord
        let rows: [String: ChapterRecord]
        let defaults: UserDefaults
        let suite: String

        var chapter: ReaderChapter { model.engine!.chapterList[0] }

        func progress(_ key: String) throws -> Double {
            try client.reader.read { db in
                try ChapterRecord.fetchOne(db, key: rows[key]!.id!.rawValue)!.progress
            }
        }

        func discard() {
            defaults.removePersistentDomain(forName: suite)
        }
    }

    private func reader(
        tracked: Bool = false, incognito: IncognitoMode = .off, pages: [String: Int] = [:],
        now: @escaping () -> Date = { .now }
    ) async throws -> Reader {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try await client.writer.write {
            db -> (SeriesRecord, [String: ChapterRecord]) in
            let series = try Seed.series(title: "Test Series", in: db)
            let first = try Seed.origin(
                "first", series: series, source: Seed.source("moe.test.a", in: db), in: db)
            let second = try Seed.origin(
                "second", series: series, source: Seed.source("moe.test.b", in: db), priority: 1,
                in: db)
            if tracked {
                var link = SeriesTrackerRecord(
                    seriesId: series.id!, tracker: .anilist, remoteId: 1, remoteTitle: "")
                try link.insert(db)
            }
            return (
                series,
                [
                    "1a": try Seed.chapter(1, origin: first, in: db),
                    "1b": try Seed.chapter(1, origin: second, scanlator: "Other", in: db),
                    "2a": try Seed.chapter(2, origin: first, in: db),
                ]
            )
        }

        let suite = "moe.aletheia.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        ReaderSettings(defaults: defaults).incognitoMode = incognito
        let sources = ["moe.test.a", "moe.test.b"].map { slug -> FakeSource in
            var source = FakeSource(slug: slug)
            source.pages = (0..<(pages[slug] ?? 5)).map {
                PageURL(index: $0, url: Seed.url.appending(path: "\($0)"))
            }
            return source
        }
        let registry = Compositor.Registry(sources: sources, database: client)
        let authority = TrackerAuthority(
            network: NetworkService(), services: [:], keychain: KeychainStore(service: suite))

        let model = ReaderViewModel(
            seriesId: seeded.0.id!,
            chapterId: seeded.1["1a"]!.id!,
            database: client,
            registry: registry,
            trackers: Compositor.Trackers(database: client, authority: authority, services: [:]),
            assets: Compositor.Assets(
                database: client, registry: registry, network: NetworkService()),
            settings: ReaderSettings(defaults: defaults),
            now: now
        )
        await model.load()

        return Reader(
            model: model, client: client, series: seeded.0, rows: seeded.1, defaults: defaults,
            suite: suite)
    }

    @Test
    func progressAcrossOrigins() async throws {
        let reader = try await reader()
        defer { reader.discard() }

        reader.model.track(chapter: reader.chapter, page: 1, total: 4)
        await reader.model.background()

        #expect(try reader.progress("1a") == 0.5)
        #expect(try reader.progress("1b") == 0.5)
        #expect(try reader.progress("2a") == 0)
    }

    @Test
    func progressNeverRetreats() async throws {
        let reader = try await reader()
        defer { reader.discard() }

        reader.model.track(chapter: reader.chapter, page: 3, total: 4)
        await reader.model.background()

        #expect(try reader.progress("1a") == 1)

        reader.model.track(chapter: reader.chapter, page: 0, total: 4)
        await reader.model.background()

        #expect(try reader.progress("1a") == 1)
    }

    @Test
    func finishMarksReadAndQueues() async throws {
        let reader = try await reader(tracked: true)
        defer { reader.discard() }

        await reader.model.complete(reader.chapter, pages: 4)

        #expect(try reader.progress("1a") == 1)
        #expect(try reader.progress("1b") == 1)
        let pending = try await reader.client.reader.read { db in
            try SeriesTrackerRecord.fetchOne(db)?.pendingProgress
        }
        #expect(pending == 1)
    }

    @Test
    func seriesMovesToReading() async throws {
        let frozen = Date(timeIntervalSince1970: 1_767_571_200)
        let reader = try await reader(now: { frozen })
        defer { reader.discard() }

        reader.model.track(chapter: reader.chapter, page: 0, total: 4)
        await reader.model.background()

        let series = try await reader.client.reader.read { db in
            try SeriesRecord.fetchOne(db, key: reader.series.id!.rawValue)!
        }
        #expect(series.status == .reading)
        #expect(series.lastReadDate == frozen)
    }

    @Test
    func saveThrottle() async throws {
        let frozen = Date(timeIntervalSince1970: 1_767_571_200)
        let reader = try await reader(now: { frozen })
        defer { reader.discard() }

        reader.model.track(chapter: reader.chapter, page: 0, total: 5)
        await reader.model.drainWork()

        #expect(try reader.progress("1a") == 0.2)

        reader.model.track(chapter: reader.chapter, page: 1, total: 5)
        reader.model.track(chapter: reader.chapter, page: 2, total: 5)
        await reader.model.drainWork()

        #expect(try reader.progress("1a") == 0.2)

        await reader.model.background()

        #expect(try reader.progress("1a") == 0.6)
    }

    @Test
    func sessionRecorded() async throws {
        let frozen = Date(timeIntervalSince1970: 1_767_571_200)
        let reader = try await reader(now: { frozen })
        defer { reader.discard() }

        reader.model.track(chapter: reader.chapter, page: 0, total: 4)
        await reader.model.complete(reader.chapter, pages: 4)
        await reader.model.background()

        let session = try await reader.client.reader.read { db in
            try ReadingSessionRecord.fetchOne(db)
        }
        #expect(session?.seriesId == reader.series.id!)
        #expect(session?.chaptersRead == 1)
        #expect(session?.pagesRead == 3)
        #expect(session?.startedDate == frozen)
        #expect(session?.endedDate == frozen)

        let event = try await reader.client.reader.read { db in
            try ReadingEventRecord.fetchOne(db)
        }
        #expect(event?.kind == .chapterCompleted)
        #expect(event?.chapterNumber == 1)
        #expect(event?.seriesTitle == "Test Series")
        #expect(event?.occurredDate == frozen)
    }

    @Test
    func closeFlushesLastPosition() async throws {
        let reader = try await reader()
        defer { reader.discard() }

        reader.model.track(chapter: reader.chapter, page: 0, total: 5)
        reader.model.track(chapter: reader.chapter, page: 3, total: 5)
        await reader.model.close()

        #expect(try reader.progress("1a") == 0.8)
    }

    @Test
    func swapKeepsPage() async throws {
        let reader = try await reader(pages: ["moe.test.b": 7])
        defer { reader.discard() }
        let engine = try #require(reader.model.engine)
        let chapter = reader.chapter.id
        engine.goToPage(3)
        await reader.model.loadSlots()
        let options = try #require(reader.model.slot(for: 1)?.options)
        let other = try #require(options.first { $0.id == reader.rows["1b"]!.id! })
        let own = try #require(options.first { $0.id == reader.rows["1a"]!.id! })

        await reader.model.swap(to: other, for: chapter)

        #expect(reader.model.activeRow(for: chapter) == other.id)
        #expect(engine.pageCount == 7)
        #expect(engine.page == 3)

        await reader.model.swap(to: own, for: chapter)

        #expect(reader.model.activeRow(for: chapter) == ChapterRecord.ID(rawValue: chapter))
        #expect(engine.pageCount == 5)
        #expect(engine.page == 3)
    }

    @Test
    func settersPersist() async throws {
        let reader = try await reader()
        defer { reader.discard() }
        let settings = ReaderSettings(defaults: reader.defaults)

        reader.model.setDim(0.3)
        reader.model.setGrayscale(true)
        reader.model.setWarmth(0.2)
        reader.model.setKeepScreenOn(true)
        reader.model.setChromeTint(0.5)
        reader.model.setPrefetchCount(6)
        reader.model.setHorizontalPadding(12)
        reader.model.setAutoScrollSpeed(400)
        reader.model.setAutoAdvanceInterval(7)

        let configuration = try #require(reader.model.engine?.configuration)
        #expect(settings.dim == 0.3)
        #expect(configuration.dim == 0.3)
        #expect(settings.grayscale)
        #expect(configuration.grayscale)
        #expect(settings.warmth == 0.2)
        #expect(configuration.warmth == 0.2)
        #expect(settings.keepScreenOn)
        #expect(configuration.keepScreenOn)
        #expect(settings.chromeTint == 0.5)
        #expect(configuration.chromeTint == 0.5)
        #expect(settings.prefetchCount == 6)
        #expect(configuration.prefetchCount == 6)
        #expect(settings.horizontalPadding == 12)
        #expect(configuration.horizontalPadding == 12)
        #expect(settings.autoScrollSpeed == 400)
        #expect(configuration.autoScrollSpeed == 400)
        #expect(settings.autoAdvanceInterval == 7)
        #expect(configuration.autoAdvanceInterval == 7)
    }

    @Test(.timeLimit(.minutes(1)))
    func setModePersistsPerSeries() async throws {
        let reader = try await reader()
        defer { reader.discard() }
        let id = reader.series.id!.rawValue

        reader.model.setMode(.rightToLeft)

        #expect(reader.model.engine?.configuration.mode == .rightToLeft)
        let orientations = ValueObservation.tracking { db in
            try SeriesRecord.fetchOne(db, key: id)?.orientation
        }
        .values(in: reader.client.reader)
        for try await orientation in orientations where orientation == .rightToLeft { break }
    }

    @Test
    func strictSavesNothing() async throws {
        let reader = try await reader(tracked: true, incognito: .strict)
        defer { reader.discard() }

        reader.model.track(chapter: reader.chapter, page: 2, total: 5)
        await reader.model.complete(reader.chapter, pages: 5)
        await reader.model.background()

        #expect(try reader.progress("1a") == 0)
        let events = try await reader.client.reader.read { db in
            try ReadingEventRecord.fetchCount(db)
        }
        let sessions = try await reader.client.reader.read { db in
            try ReadingSessionRecord.fetchCount(db)
        }
        #expect(events == 0)
        #expect(sessions == 0)
        let engine = try #require(reader.model.engine)
        let trackers = engine.separator(for: .after(reader.chapter.id), direction: .forward)
            .trackers
        #expect(trackers.map(\.state) == [.paused])
    }

    @Test
    func keepingProgressSavesProgressOnly() async throws {
        let reader = try await reader(incognito: .keepingProgress)
        defer { reader.discard() }

        reader.model.track(chapter: reader.chapter, page: 2, total: 5)
        await reader.model.complete(reader.chapter, pages: 5)
        await reader.model.background()

        #expect(try reader.progress("1a") == 1)
        let events = try await reader.client.reader.read { db in
            try ReadingEventRecord.fetchCount(db)
        }
        let sessions = try await reader.client.reader.read { db in
            try ReadingSessionRecord.fetchCount(db)
        }
        #expect(events == 0)
        #expect(sessions == 0)
    }
}

@MainActor
@Suite("ReaderViewModel.Load")
struct ReaderViewModelLoadTests {

    @Test
    func retryClearsFailure() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, origin) = try await client.writer.write { db -> (SeriesRecord, OriginRecord) in
            let series = try Seed.series(title: "Test Series", in: db)
            let origin = try Seed.origin(series: series, source: Seed.source(in: db), in: db)
            return (series, origin)
        }

        let suite = "moe.aletheia.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var source = FakeSource()
        source.pages = (0..<5).map { PageURL(index: $0, url: Seed.url.appending(path: "\($0)")) }
        let registry = Compositor.Registry(sources: [source], database: client)
        let authority = TrackerAuthority(
            network: NetworkService(), services: [:], keychain: KeychainStore(service: suite))

        let model = ReaderViewModel(
            seriesId: series.id!,
            chapterId: ChapterRecord.ID(rawValue: 1),
            database: client,
            registry: registry,
            trackers: Compositor.Trackers(database: client, authority: authority, services: [:]),
            assets: Compositor.Assets(
                database: client, registry: registry, network: NetworkService()),
            settings: ReaderSettings(defaults: defaults)
        )
        await model.load()
        try #require(model.failure != nil)

        _ = try await client.writer.write { db in try Seed.chapter(1, origin: origin, in: db) }

        await model.load()

        #expect(model.failure == nil)
        #expect(model.engine != nil)
    }
}
