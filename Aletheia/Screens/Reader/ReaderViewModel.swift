//
//  ReaderViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import GRDB
import Observation
import SwiftUI
import Tagged
import UIKit

@MainActor
@Observable
final class ReaderViewModel {
    private let seriesId: SeriesRecord.ID
    private let startingChapter: ChapterRecord.ID
    private let startingPage: Int?
    private let database: DatabaseClient
    private let registry: Compositor.Registry
    private let trackers: Compositor.Trackers
    private let assets: Compositor.Assets
    private let downloads: Compositor.Downloads?
    private let settings: ReaderSettings
    private let now: () -> Date

    private let fill = ChapterFill()

    let translation = TranslationStore()

    private(set) var engine: ReaderEngine?
    private(set) var failure: Failure?

    private(set) var slots: [ChapterSlot] = []
    private(set) var isLoadingSlots = false

    private(set) var fills: [ReaderChapter.ID: ChapterRecord.ID] = [:]

    var isOverlayVisible = true
    var isShowingTapZones = false
    private(set) var isFlashingTapZones = false

    @ObservationIgnored private var reached: [ChapterRecord.ID: (page: Int, total: Int)] = [:]
    @ObservationIgnored private var saved: [ChapterRecord.ID: Int] = [:]
    @ObservationIgnored private var lastSave: Date?
    @ObservationIgnored private var stored: [ChapterRecord.ID: Double] = [:]
    private var icons: [ReaderChapter.ID: URL] = [:]
    @ObservationIgnored private var numbers: [ChapterRecord.ID: Double] = [:]
    @ObservationIgnored private var titles: [ChapterRecord.ID: String] = [:]

    @ObservationIgnored private(set) var seriesTitle = ""

    var explainingGap: ReaderSeparatorModel.Gap?

    var pageSave: PageSave?
    var bookmarkOutcome: BookmarkOutcome?
    private(set) var incognitoMode: IncognitoMode

    @ObservationIgnored private var sourceNames: [String] = []

    @ObservationIgnored private var completable = false {
        didSet { engine?.setCompletable(completable) }
    }

    @ObservationIgnored private var sessionStart: Date?
    @ObservationIgnored private var entered: [ChapterRecord.ID: Int] = [:]
    @ObservationIgnored private var sessionChaptersRead = 0
    @ObservationIgnored private var finished: Set<Double> = []

    @ObservationIgnored private var trackerRows: [ReaderSeparatorModel.Tracker] = []
    @ObservationIgnored private var awaitingTrackers: Set<ReaderChapter.ID> = []
    @ObservationIgnored private var trackerWatch: Task<Void, Never>?

    func sourceIcon(for chapter: ReaderChapter.ID?) -> URL? {
        chapter.flatMap { icons[$0] }
    }

    private nonisolated static func shown(_ classification: Classification?) -> Classification? {
        #if DEBUG
        DemoMode.visibleClassification(classification)
        #else
        classification
        #endif
    }

    func info() async -> Info? {
        #if DEBUG
        do { try await DemoMode.park("reader-info") } catch { return nil }
        #endif

        return try? await database.reader.read { [seriesId, assets] db in
            guard
                let row =
                    try RichfulEntryView
                    .filter(RichfulEntryView.Columns.seriesId == seriesId.rawValue)
                    .fetchOne(db)
            else { return nil }

            let record = try row.sourceId.flatMap { try SourceRecord.fetchOne(db, key: $0) }

            return Info(
                title: row.title,
                cover: assets.local(for: row.path) ?? row.cover,
                referer: record?.referer,
                sourceSlug: record?.slug,
                authors: row.authors.flatMap { $0.isEmpty ? nil : $0 },
                synopsis: row.synopsis.flatMap { $0.isEmpty ? nil : $0 },
                tags: row.tags.map { $0.components(separatedBy: ", ") } ?? [],
                classification: Self.shown(row.classification),
                publication: row.publication
            )
        }
    }

    @ObservationIgnored private var flash: Task<Void, Never>?

    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var committing: Task<Void, Never>?
    @ObservationIgnored private var closed = false
    @ObservationIgnored private var loading = false
    @ObservationIgnored private var assertion: UIBackgroundTaskIdentifier = .invalid

    private enum Save {
        static let throttle: TimeInterval = 3
    }

    private enum Commit {
        static let assertion = "reader.commit"
    }

    private enum Flash {
        static let duration: Duration = .seconds(3)
        static let settle: Animation = .easeOut(duration: 0.2)
    }

    init(
        seriesId: SeriesRecord.ID,
        chapterId: ChapterRecord.ID,
        startingPage: Int? = nil,
        database: DatabaseClient,
        registry: Compositor.Registry,
        trackers: Compositor.Trackers,
        assets: Compositor.Assets,
        downloads: Compositor.Downloads? = nil,
        settings: ReaderSettings = .standard,
        now: @escaping () -> Date = { .now }
    ) {
        self.seriesId = seriesId
        self.startingChapter = chapterId
        self.startingPage = startingPage
        self.database = database
        self.registry = registry
        self.trackers = trackers
        self.assets = assets
        self.downloads = downloads
        self.settings = settings
        self.now = now
        self.incognitoMode = settings.incognitoMode
        self.tapZone = settings.tapZone
        self.isTapZoneFlipped = settings.tapZonesReversed
    }

    // MARK: Lifecycle

    func load() async {
        guard engine == nil, !closed, !loading else { return }
        loading = true
        defer { loading = false }
        failure = nil

        do {
            #if DEBUG
            try await DemoMode.park("reader")
            try DemoMode.fault("reader")
            #endif

            let snapshot = try await database.reader.read { [seriesId, startingChapter] db in
                try Self.opening(for: seriesId, tapped: startingChapter, in: db)
            }
            guard !closed else { return }

            let loaded = snapshot.chapters
            guard !loaded.isEmpty else {
                failure = Failure(
                    title: "No Chapters",
                    message: "No installed source has chapters for this series.",
                    isRetryable: false
                )
                return
            }

            seriesTitle = snapshot.title
            completable = snapshot.completable

            trackerRows = snapshot.trackers
            .sorted { $0.tracker.rawValue < $1.tracker.rawValue }
            .map { link in
                ReaderSeparatorModel.Tracker(
                    id: link.tracker.rawValue,
                    name: link.tracker.name,
                    icon: link.tracker.icon,
                    state: .queued
                )
            }

            sourceNames =
                loaded
                .compactMap(\.sourceSlug)
                .reduce(into: [String]()) { names, slug in
                    guard let name = registry.source(slug: slug)?.descriptor.name,
                        !names.contains(name)
                    else { return }
                    names.append(name)
                }

            loaded.forEach { chapter in
                stored[ChapterRecord.ID(rawValue: chapter.id)] = chapter.progress
                numbers[ChapterRecord.ID(rawValue: chapter.id)] = chapter.number
                titles[ChapterRecord.ID(rawValue: chapter.id)] = chapter.title
                icons[chapter.id] =
                    chapter.sourceSlug
                    .flatMap { registry.source(slug: $0) }?
                    .descriptor.icon
            }

            var configuration = ReaderConfiguration()
            configuration.mode = snapshot.orientation.resolved(tags: snapshot.tags)
            configuration.dim = settings.dim
            configuration.grayscale = settings.grayscale
            configuration.warmth = settings.warmth
            configuration.keepScreenOn = settings.keepScreenOn
            configuration.chromeTint = settings.chromeTint
            configuration.prefetchCount = settings.prefetchCount
            configuration.horizontalPadding = settings.horizontalPadding
            configuration.autoScrollSpeed = settings.autoScrollSpeed
            configuration.autoAdvanceInterval = settings.autoAdvanceInterval

            let engine = ReaderEngine(
                chapters: loaded.map {
                    ReaderChapter(id: $0.id, number: $0.number, title: $0.title)
                },
                series: seriesTitle,
                boundaries: Self.boundaries(across: loaded),
                source: SeriesPageSource(database: database, registry: registry, fill: fill),
                configuration: configuration
            )
            bind(engine)
            self.engine = engine
            engine.setCompletable(completable)
            setTrackerDefaults()
            watchTrackers()
            if incognitoMode != .strict { sessionStart = now() }

            let progress = stored[ChapterRecord.ID(rawValue: snapshot.opening)]
            await engine.open(snapshot.opening, progress: progress, page: startingPage)
        } catch {
            guard !closed, !Failure.isCancellation(error) else { return }
            failure = Failure(error, fallback: "Couldn't Open This Series")
            AppLog.shared.log(
                "reader open failed \(seriesId.rawValue) - \(error)", category: .reader)
        }
    }

    func close() async {
        closed = true
        flash?.cancel()
        trackerWatch?.cancel()
        trackerWatch = nil
        engine?.close()
        await commit()
        downloads?.deleteAfterReading(series: seriesId, finished: Array(finished))
    }

    private func commit() async {
        let previous = committing
        let task = Task { @MainActor [self] in
            await previous?.value

            beginAssertion()
            defer { endAssertion() }

            await drainWork()
            await flush()
            await endSession()
        }
        committing = task
        await task.value
    }

    func drainWork() async {
        while let pending = work {
            await pending.value
            if work == pending { work = nil }
        }
    }

    private func beginAssertion() {
        guard assertion == .invalid else { return }

        assertion = UIApplication.shared.beginBackgroundTask(withName: Commit.assertion) {
            [weak self] in
            Task { @MainActor in self?.endAssertion() }
        }
    }

    private func endAssertion() {
        guard assertion != .invalid else { return }

        UIApplication.shared.endBackgroundTask(assertion)
        assertion = .invalid
    }

    private func enqueue(_ operation: @escaping () async -> Void) {
        let previous = work

        work = Task { @MainActor in
            await previous?.value
            await operation()
        }
    }

    // MARK: Scene lifecycle

    func background() async {
        await commit()
    }

    func foreground() async {
        await committing?.value
        guard !closed, engine != nil, incognitoMode != .strict, sessionStart == nil else { return }
        sessionStart = now()
        entered = reached.mapValues(\.page)
        sessionChaptersRead = 0
    }

    // MARK: Source switching

    func slot(for number: Double?) -> ChapterSlot? {
        guard let number else { return nil }
        return slots.first { $0.number == number }
    }

    func activeRow(for chapter: ReaderChapter.ID) -> ChapterRecord.ID {
        fills[chapter] ?? ChapterRecord.ID(rawValue: chapter)
    }

    func supportsComments(slug: String) -> Bool {
        #if DEBUG
        if DemoMode.holds("comments-unsupported") { return false }

        if DemoComments.isOn { return true }
        #endif

        return registry.source(slug: slug)?.capabilities.contains(.comments) == true
    }

    private func commenting(_ slug: String?) -> (any CommentingSource)? {
        guard let slug, let source = registry.source(slug: slug),
            source.capabilities.contains(.comments)
        else { return nil }
        return source as? any CommentingSource
    }

    func comments(
        for option: ChapterSlot.Option,
        next: CommentPage.Token?
    ) async throws -> CommentPage {
        #if DEBUG
        try await DemoMode.park("reader-comments")
        try DemoMode.fault("reader-comments")
        if DemoComments.isOn { return DemoComments.page() }
        #endif

        guard let source = commenting(option.sourceSlug) else {
            throw ReaderError.unavailable(option.id.rawValue)
        }

        return try await source.comments(
            seriesSlug: option.seriesSlug,
            chapterSlug: option.chapterSlug,
            next: next
        )
    }

    func replies(
        for option: ChapterSlot.Option,
        commentId: String
    ) async throws -> [Comment] {
        #if DEBUG
        if DemoComments.isOn { return [] }
        #endif

        guard let source = commenting(option.sourceSlug) else {
            throw ReaderError.unavailable(option.id.rawValue)
        }

        return try await source.replies(for: commentId)
    }

    func swap(to option: ChapterSlot.Option, for chapter: ReaderChapter.ID) async {
        guard let engine, option.id != activeRow(for: chapter) else { return }

        await fill.set(option.id, for: chapter)
        fills[chapter] = option.id.rawValue == chapter ? nil : option.id
        icons[chapter] = option.sourceIcon
        translation.clear()
        await engine.reload(chapter)
    }

    func reloadCurrentChapter() async {
        guard let engine, let chapter = engine.current?.id else { return }

        translation.clear()
        await engine.reload(chapter, discardingNeighbours: true, bypassingCache: true)
    }

    // MARK: Chapter list

    func loadSlots() async {
        guard !isLoadingSlots else { return }
        isLoadingSlots = true
        defer { isLoadingSlots = false }

        await flush()

        do {
            #if DEBUG
            try await DemoMode.park("reader-chapters")
            #endif

            let rows = try await database.reader.read { [seriesId] db in
                try Self.slotRows(for: seriesId, in: db)
            }
            slots = ChapterSlot.group(rows) { [registry] slug in
                registry.source(slug: slug)?.descriptor.icon
            }

            #if DEBUG
            if DemoMode.holds("reader-slots-empty") { slots = [] }
            #endif
        } catch {
            AppLog.shared.log(
                "chapter list load failed \(seriesId.rawValue) - \(error)", category: .reader)
        }
    }

    // MARK: Settings

    func setIncognitoMode(_ mode: IncognitoMode) async {
        guard mode != incognitoMode else { return }

        await drainWork()
        if incognitoMode.savesProgress { await flush() }
        await endSession()

        saved = reached.mapValues(\.page)
        entered = reached.mapValues(\.page)
        sessionChaptersRead = 0
        lastSave = nil

        incognitoMode = mode
        settings.incognitoMode = mode
        setTrackerDefaults()
        sessionStart = mode == .strict ? nil : now()
    }

    func setMode(_ mode: Orientation) {
        guard var configuration = engine?.configuration else { return }
        configuration.mode = mode
        engine?.update(configuration)

        Task { [database, seriesId] in
            do {
                try await database.writer.write { db in
                    _ =
                        try SeriesRecord
                        .filter(SeriesRecord.Columns.id == seriesId.rawValue)
                        .updateAll(db, SeriesRecord.Columns.orientation.set(to: mode.rawValue))
                }
            } catch {
                AppLog.shared.log(
                    "orientation save failed - \(error)", category: .reader)
            }
        }
    }

    func setDim(_ value: Double) {
        guard var configuration = engine?.configuration else { return }
        configuration.dim = value
        settings.dim = value
        engine?.update(configuration)
    }

    func setGrayscale(_ value: Bool) {
        guard var configuration = engine?.configuration else { return }
        configuration.grayscale = value
        settings.grayscale = value
        engine?.update(configuration)
    }

    func setWarmth(_ value: Double) {
        guard var configuration = engine?.configuration else { return }
        configuration.warmth = value
        settings.warmth = value
        engine?.update(configuration)
    }

    func setKeepScreenOn(_ value: Bool) {
        guard var configuration = engine?.configuration else { return }
        configuration.keepScreenOn = value
        settings.keepScreenOn = value
        engine?.update(configuration)
    }

    func setChromeTint(_ value: Double) {
        guard var configuration = engine?.configuration else { return }
        configuration.chromeTint = value
        settings.chromeTint = value
        engine?.update(configuration)
    }

    func setPrefetchCount(_ value: Int) {
        guard var configuration = engine?.configuration else { return }
        configuration.prefetchCount = value
        settings.prefetchCount = value
        engine?.update(configuration)
    }

    func setHorizontalPadding(_ value: CGFloat) {
        guard var configuration = engine?.configuration else { return }
        configuration.horizontalPadding = value
        settings.horizontalPadding = value
        engine?.update(configuration)
    }

    func setAutoScrollSpeed(_ value: CGFloat) {
        guard var configuration = engine?.configuration else { return }
        configuration.autoScrollSpeed = value
        settings.autoScrollSpeed = value
        engine?.update(configuration)
    }

    func setAutoAdvanceInterval(_ value: TimeInterval) {
        guard var configuration = engine?.configuration else { return }
        configuration.autoAdvanceInterval = value
        settings.autoAdvanceInterval = value
        engine?.update(configuration)
    }

    // MARK: Tap zones

    private(set) var tapZone: ReaderTapZones.Layout
    private var isTapZoneFlipped: Bool

    var tapZonesReversed: Bool {
        ReaderTapZones.reversed(
            for: engine?.configuration.mode ?? .leftToRight,
            manual: isTapZoneFlipped
        )
    }

    var isReadingRightToLeft: Bool {
        engine?.configuration.mode.isRightToLeft ?? false
    }

    func setTapZone(_ layout: ReaderTapZones.Layout) {
        guard layout != tapZone else { return }
        tapZone = layout
        settings.tapZone = layout
        flashTapZones()
    }

    func setTapZonesReversed(_ value: Bool) {
        let manual = value != isReadingRightToLeft
        guard manual != isTapZoneFlipped else { return }
        isTapZoneFlipped = manual
        settings.tapZonesReversed = manual
        flashTapZones()
    }

    func flashTapZones() {
        guard tapZone != .off, !closed else { return }

        flash?.cancel()
        flash = Task { [weak self] in
            withAnimation(Flash.settle) { self?.isFlashingTapZones = true }
            try? await Task.sleep(for: Flash.duration)
            guard !Task.isCancelled else { return }
            withAnimation(Flash.settle) { self?.isFlashingTapZones = false }
        }
    }

    // MARK: Tap handling

    var chrome: ReaderChrome {
        if translation.mode.isActive { return .translating }
        return isOverlayVisible ? .standard : .hidden
    }

    func show(_ placed: TranslationStore.Placed) {
        engine?.goToPage(placed.page.index)
        translation.focused = placed.droplet.id
    }

    func handleTap(at point: CGPoint) {
        guard !translation.mode.isActive else { return }
        guard let engine, surfaceFrame.width > 0, surfaceFrame.height > 0 else { return }

        let local = CGPoint(
            x: point.x - surfaceFrame.minX,
            y: point.y - surfaceFrame.minY
        )

        switch ReaderTapZones.action(
            at: local,
            in: surfaceFrame.size,
            layout: tapZone,
            reversed: tapZonesReversed,
            zoomed: engine.isZoomed
        ) {
        case .previous:
            engine.advance(forward: false)
        case .next:
            engine.advance(forward: true)
        case .menu:
            isOverlayVisible.toggle()
        }
    }

    // MARK: Private

    private struct Opening: Sendable {
        let chapters: [StoredChapter]
        let opening: ReaderChapter.ID
        let orientation: Orientation
        let tags: Set<String>
        let title: String
        let completable: Bool
        let trackers: [SeriesTrackerRecord]
    }

    nonisolated private static func opening(
        for seriesId: SeriesRecord.ID,
        tapped: ChapterRecord.ID,
        in db: Database
    ) throws -> Opening {
        let chapters = try Self.chapters(for: seriesId, in: db)
        let series = try SeriesRecord.fetchOne(db, key: seriesId.rawValue)
        let tags =
            try TagRecord
            .joining(
                required: TagRecord.seriesTags
                    .filter(SeriesTagRecord.Columns.seriesId == seriesId.rawValue)
            )
            .select(TagRecord.Columns.normalizedName, as: String.self)
            .fetchSet(db)
        let title =
            try String.fetchOne(
                db,
                sql: """
                    SELECT \(EntryView.Columns.title.name)
                    FROM \(EntryView.databaseTableName)
                    WHERE \(EntryView.Columns.seriesId.name) = ?
                    """,
                arguments: [seriesId.rawValue]
            ) ?? ""
        let trackers =
            try SeriesTrackerRecord
            .filter(SeriesTrackerRecord.Columns.seriesId == seriesId.rawValue)
            .fetchAll(db)

        return Opening(
            chapters: chapters,
            opening: try resolve(tapped, among: chapters, in: db),
            orientation: series?.orientation ?? .unknown,
            tags: tags,
            title: title,
            completable: try completable(series, in: db),
            trackers: trackers
        )
    }

    nonisolated static func resolve(
        _ tapped: ChapterRecord.ID,
        among chapters: [StoredChapter],
        in db: Database
    ) throws -> ReaderChapter.ID {
        if chapters.contains(where: { $0.id == tapped.rawValue }) { return tapped.rawValue }

        let number = try Double.fetchOne(
            db,
            sql: """
                SELECT \(ChapterRecord.Columns.number.name)
                FROM \(ChapterRecord.databaseTableName)
                WHERE id = ?
                """,
            arguments: [tapped.rawValue]
        )

        guard let number else { return tapped.rawValue }
        return chapters.first { $0.number == number }?.id ?? tapped.rawValue
    }

    nonisolated static func boundaries(
        across chapters: [StoredChapter]
    ) -> [ReaderChapter.ID: ReaderBoundaryInfo] {
        var result: [ReaderChapter.ID: ReaderBoundaryInfo] = [:]

        for (previous, next) in zip(chapters, chapters.dropFirst()) {
            var continuity = ReaderSeparatorModel.Continuity()
            if previous.sourceName != next.sourceName { continuity.source = next.sourceName }
            if previous.scanlator != next.scanlator { continuity.scanlator = next.scanlator }
            if previous.language != next.language { continuity.language = next.language.rawValue }

            let gap = ReaderSeparatorModel.Gap.between(previous.number, next.number)
            guard !continuity.isEmpty || gap != nil else { continue }

            result[previous.id] = ReaderBoundaryInfo(
                continuity: continuity.isEmpty ? nil : continuity,
                gap: gap
            )
        }

        return result
    }

    private func bind(_ engine: ReaderEngine) {
        engine.onPageChanged = { [weak self] chapter, index, total in
            self?.track(chapter: chapter, page: index, total: total)
        }

        engine.onChapterChanged = { [weak self] chapter, explicit in
            guard let self else { return }
            enqueue { [weak self] in await self?.flush() }

            self.translation.clear()

            AccessibilityNotification.Announcement(
                String(localized: "Chapter \(ReadingFormat.number(chapter.number))")
            ).post()
        }

        engine.onChapterFinished = { [weak self] chapter, pages in
            self?.enqueue { [weak self] in await self?.complete(chapter, pages: pages) }
        }

        engine.onSingleTap = { [weak self] point in
            self?.handleTap(at: point)
        }

        engine.onMarkCompleted = { [weak self] in
            self?.enqueue { [weak self] in await self?.markCompleted() }
        }

        engine.onRetryTracker = { [weak self] chapter, service in
            self?.retryTracker(service, on: chapter)
        }
        engine.onPageSaved = { [weak self] result in
            guard let self else { return }
            switch result {
            case .success:
                pageSave = .saved

            case .failure(let error):
                pageSave = .failed(Failure(error, fallback: "Couldn't Save Page"))
            }
        }
        engine.onBookmarkPanel = { [weak self] page, snapshot in
            self?.enqueue { [weak self] in await self?.bookmarkPanel(page, snapshot: snapshot) }
        }
        engine.onExplainGap = { [weak self] gap in
            guard let self else { return }
            explainingGap = .init(
                from: gap.from,
                to: gap.to,
                count: gap.count,
                sources: sourceNames
            )
        }
    }

    @ObservationIgnored var surfaceFrame: CGRect = .zero

    func track(chapter: ReaderChapter, page: Int, total: Int) {
        let id = ChapterRecord.ID(rawValue: chapter.id)
        if entered[id] == nil { entered[id] = page }
        let best = max(reached[id]?.page ?? 0, page)
        reached[id] = (best, total)

        enqueue { [weak self] in await self?.save(id, throttled: true) }
    }

    func complete(_ chapter: ReaderChapter, pages: Int) async {
        let id = ChapterRecord.ID(rawValue: chapter.id)
        let total = reached[id]?.total ?? pages
        guard total > 0 else { return }

        reached[id] = (total - 1, total)
        finished.insert(chapter.number)
        await save(id, throttled: false)
        await record(chapter)
    }

    private func record(_ chapter: ReaderChapter) async {
        guard incognitoMode.updatesTrackers else {
            engine?.setEvent(nil, for: chapter.id)
            pauseTrackers(on: chapter.id)
            return
        }

        let recordsActivity = incognitoMode.recordsActivity
        engine?.setEvent(recordsActivity ? .recording : nil, for: chapter.id)
        let date = now()

        do {
            let links = try await database.writer.write {
                [seriesId, seriesTitle] db -> [SeriesTrackerRecord] in
                if recordsActivity {
                    var event = ReadingEventRecord(
                        kind: .chapterCompleted,
                        seriesId: seriesId,
                        seriesTitle: seriesTitle,
                        chapterNumber: chapter.number,
                        occurredDate: date
                    )
                    try event.insert(db)
                }

                try SeriesRecord.markRead(seriesId, at: date, db: db)

                return
                    try SeriesTrackerRecord
                    .filter(SeriesTrackerRecord.Columns.seriesId == seriesId.rawValue)
                    .fetchAll(db)
            }
            sessionChaptersRead += 1
            engine?.setEvent(recordsActivity ? .recorded : nil, for: chapter.id)
            mark(chapter, links: links)
        } catch {
            engine?.setEvent(nil, for: chapter.id)
            AppLog.shared.log(
                "couldn't mark chapter \(chapter.id) read: \(error)", category: .reader)
        }
    }

    // MARK: Bookmarks

    private func bookmarkPanel(_ page: ReaderPage, snapshot: UIImage?) async {
        let id = ChapterRecord.ID(rawValue: page.chapter)
        guard let number = numbers[id], let title = titles[id], let snapshot else {
            bookmarkOutcome = .failed
            return
        }

        do {
            #if DEBUG
            try DemoMode.fault("reader-bookmark")
            #endif

            let stored = try await Task.detached(priority: .userInitiated) { [store = assets.store] in
                try snapshot.pngData().map {
                    try store.storeLocal($0, key: UUID().uuidString, folder: Constants.Paths.panels)
                }
            }.value
            guard let path = stored else {
                bookmarkOutcome = .failed
                return
            }

            let bookmarkId = try await database.writer.write { [seriesId, seriesTitle] db in
                var bookmark = PanelBookmarkRecord(
                    seriesId: seriesId,
                    seriesTitle: seriesTitle,
                    chapterNumber: number,
                    chapterTitle: title,
                    index: page.index,
                    path: path
                )
                try bookmark.insert(db)
                return bookmark.id
            }
            guard let bookmarkId else {
                bookmarkOutcome = .failed
                return
            }
            bookmarkOutcome = .saved(bookmarkId)
        } catch {
            bookmarkOutcome = .failed
            AppLog.shared.log(
                "panel bookmark failed - \(error)", category: .reader)
        }
    }

    func setBookmarkNote(_ note: String, for id: PanelBookmarkRecord.ID) async {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        do {
            try await database.writer.write { db in
                _ =
                    try PanelBookmarkRecord
                    .filter(key: id.rawValue)
                    .updateAll(db, PanelBookmarkRecord.Columns.note.set(to: trimmed))
            }
        } catch {
            AppLog.shared.log(
                "bookmark note save failed \(id.rawValue) - \(error)", category: .reader)
        }
    }

    // MARK: Trackers

    private func watchTrackers() {
        guard !trackerRows.isEmpty, trackerWatch == nil else { return }

        trackerWatch = Task { [weak self, database, seriesId] in
            let observation = ValueObservation.tracking { db in
                try SeriesTrackerRecord
                    .filter(SeriesTrackerRecord.Columns.seriesId == seriesId.rawValue)
                    .fetchAll(db)
            }

            do {
                for try await links in observation.values(in: database.reader) {
                    guard let self else { return }
                    self.settle(links)
                }
            } catch {
                AppLog.shared.log(
                    "tracker observation failed: \(error)", category: .reader)
            }
        }
    }

    private func mark(_ chapter: ReaderChapter, links: [SeriesTrackerRecord]) {
        guard !trackerRows.isEmpty else { return }

        var waiting = false

        for row in trackerRows {
            let tracker = Tracker(rawValue: row.id)
            let link = tracker.flatMap { value in links.first { $0.tracker == value } }

            guard let link, let tracker else {
                engine?.setTrackerState(.skipped, for: chapter.id, service: row.id)
                continue
            }

            let state = Self.initialState(
                of: link,
                stalled: trackers.needingSignIn.contains(tracker)
            )
            engine?.setTrackerState(state, for: chapter.id, service: row.id)
            waiting = waiting || state == .loading
        }

        if waiting { awaitingTrackers.insert(chapter.id) }
    }

    private func pauseTrackers(on chapter: ReaderChapter.ID) {
        for row in trackerRows {
            engine?.setTrackerState(.paused, for: chapter, service: row.id)
        }
        awaitingTrackers.remove(chapter)
    }

    private func setTrackerDefaults() {
        let state: ReaderSeparatorModel.Tracker.State =
            incognitoMode.updatesTrackers ? .queued : .paused
        engine?.setTrackers(trackerRows.map { row in
            var row = row
            row.state = state
            return row
        })
    }

    func retryTracker(_ service: String, on chapter: ReaderChapter.ID) {
        guard incognitoMode.updatesTrackers else {
            pauseTrackers(on: chapter)
            return
        }

        guard let tracker = Tracker(rawValue: service),
            trackerRows.contains(where: { $0.id == service })
        else { return }

        engine?.setTrackerState(.loading, for: chapter, service: service)
        awaitingTrackers.insert(chapter)

        Task { [seriesId, database, trackers] in
            guard
                let link = try? await database.reader.read({ db in
                    try SeriesTrackerRecord
                        .filter(SeriesTrackerRecord.Columns.seriesId == seriesId.rawValue)
                        .filter(SeriesTrackerRecord.Columns.tracker == tracker.rawValue)
                        .fetchOne(db)
                }) ?? nil
            else { return }

            trackers.retry(link)
        }
    }

    private func settle(_ links: [SeriesTrackerRecord]) {
        guard !awaitingTrackers.isEmpty else { return }

        for chapter in Array(awaitingTrackers) {
            guard let number = numbers[ChapterRecord.ID(rawValue: chapter)] else {
                awaitingTrackers.remove(chapter)
                continue
            }

            var waiting = false
            for link in links {
                let state = Self.state(
                    of: link, forChapter: number,
                    stalled: trackers.needingSignIn.contains(link.tracker))
                engine?.setTrackerState(state, for: chapter, service: link.tracker.rawValue)
                waiting = waiting || state == .loading
            }

            if !waiting { awaitingTrackers.remove(chapter) }
        }
    }

    nonisolated static func initialState(
        of link: SeriesTrackerRecord,
        stalled: Bool
    ) -> ReaderSeparatorModel.Tracker.State {
        if let reason = link.syncError { return .errored(reason) }
        if stalled { return .signedOut }
        if link.isDirty { return .loading }
        return .skipped
    }

    nonisolated static func state(
        of link: SeriesTrackerRecord,
        forChapter number: Double,
        stalled: Bool
    ) -> ReaderSeparatorModel.Tracker.State {
        if let reason = link.syncError { return .errored(reason) }
        if stalled { return .signedOut }
        if link.isDirty { return .loading }
        if Double(link.remoteProgress) >= number.rounded(.down) { return .tracked }
        return .skipped
    }

    private func endSession() async {
        guard let start = sessionStart else { return }
        sessionStart = nil

        let pages = reached.reduce(0) { sum, item in
            sum + max(0, item.value.page - (entered[item.key] ?? 0))
        }
        let chapters = sessionChaptersRead
        guard pages > 0 || chapters > 0 else { return }
        let recordsActivity = incognitoMode.recordsActivity
        let end = now()

        do {
            try await database.writer.write { [seriesId, seriesTitle] db in
                if recordsActivity {
                    var session = ReadingSessionRecord(
                        seriesId: seriesId,
                        seriesTitle: seriesTitle,
                        pagesRead: pages,
                        chaptersRead: chapters,
                        startedDate: start,
                        endedDate: end
                    )
                    try session.insert(db)
                }

                try CollectionRules.reconcile(series: seriesId, in: db)
            }
        } catch {
            AppLog.shared.log(
                "failed to record reading session - \(error)", category: .reader)
        }
    }

    private func flush() async {
        for id in reached.keys {
            await save(id, throttled: false)
        }
    }

    // MARK: Completion

    nonisolated static func completable(_ series: SeriesRecord?, in db: Database) throws
        -> Bool
    {
        guard let series, series.status != .completed else { return false }

        let primary =
            try OriginRecord
            .filter(OriginRecord.Columns.seriesId == series.id)
            .including(optional: OriginRecord.source)
            .order(
                sql: """
                    (\(SourceRecord.databaseTableName).\(SourceRecord.Columns.id.name) IS NULL
                     OR \(SourceRecord.databaseTableName).\(SourceRecord.Columns.disabled.name) = 1) ASC,
                    \(OriginRecord.databaseTableName).\(OriginRecord.Columns.priority.name) ASC,
                    \(OriginRecord.databaseTableName).\(OriginRecord.Columns.id.name) ASC
                    """
            )
            .asRequest(of: OriginRecord.self)
            .fetchOne(db)

        let primaryMetadata = try primary?.id.flatMap { originId in
            try MetadataRecord
                .filter(MetadataRecord.Columns.originId == originId)
                .fetchOne(db)?
                .id
        }

        let ids = [series.preferredPublicationId, primaryMetadata].compactMap { $0 }
        guard !ids.isEmpty else { return false }

        return try MetadataRecord
            .filter(ids.contains(MetadataRecord.Columns.id))
            .filter(MetadataRecord.Columns.publication == Publication.Completed.rawValue)
            .fetchCount(db) > 0
    }

    func markCompleted() async {
        guard completable else { return }
        completable = false
        let date = now()

        do {
            try await database.writer.write { [seriesId] db in
                let changed =
                    try SeriesRecord
                    .filter(key: seriesId.rawValue)
                    .filter(SeriesRecord.Columns.status != Status.completed.rawValue)
                    .updateAll(db, SeriesRecord.Columns.status.set(to: Status.completed.rawValue))

                if changed > 0 {
                    try SeriesEventRecord.record(.status, for: seriesId, at: date, in: db)
                }
            }
        } catch {
            completable = true
            AppLog.shared.log(
                "mark completed failed \(seriesId.rawValue) - \(error)", category: .reader)
        }
    }

    private func save(_ id: ChapterRecord.ID, throttled: Bool) async {
        guard incognitoMode.savesProgress else { return }
        guard let entry = reached[id], entry.total > 0 else { return }
        guard saved[id] != entry.page else { return }

        if throttled, let lastSave, now().timeIntervalSince(lastSave) < Save.throttle {
            return
        }

        let progress = Double(entry.page + 1) / Double(entry.total)
        guard progress > (stored[id] ?? 0) else { return }
        guard let number = numbers[id] else { return }
        let date = now()

        do {
            try await database.writer.write { [seriesId] db in
                try ChapterRecord.apply(
                    progress: progress,
                    readDate: date,
                    toNumbers: [number],
                    in: seriesId,
                    db: db
                )

                try SeriesRecord.markRead(seriesId, at: date, db: db)
            }

            saved[id] = entry.page
            stored[id] = progress
            lastSave = now()
        } catch {
            AppLog.shared.log(
                "progress save failed \(id.rawValue) - \(error)", category: .reader)
        }
    }

    struct StoredChapter: Decodable, FetchableRecord, Sendable {
        let id: Int64
        let number: Double
        let title: String
        let progress: Double
        let language: LanguageCode
        let scanlator: String
        let sourceSlug: String?
        let sourceName: String?
    }

    nonisolated static func chapters(
        for seriesId: SeriesRecord.ID,
        in db: Database
    ) throws -> [StoredChapter] {
        let sql = """
            SELECT
                c.id AS id,
                c.\(ChapterRecord.Columns.number.name) AS number,
                c.\(ChapterRecord.Columns.title.name) AS title,
                c.\(ChapterRecord.Columns.progress.name) AS progress,
                c.\(ChapterRecord.Columns.language.name) AS language,
                sc.\(ScanlatorRecord.Columns.name.name) AS scanlator,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug,
                src.\(SourceRecord.Columns.name.name) AS sourceName
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(BestChapterView.databaseTableName) bc ON bc.chapterId = c.id
            JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
            JOIN \(ScanlatorRecord.databaseTableName) sc ON sc.id = c.\(ChapterRecord.Columns.scanlatorId.name)
            LEFT JOIN \(SourceRecord.databaseTableName) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)
            WHERE bc.seriesId = ?
              AND bc.rank = 1
              AND bc.isVisible = 1
            ORDER BY bc.number ASC
            """

        return try StoredChapter.fetchAll(db, sql: sql, arguments: [seriesId.rawValue])
    }

    nonisolated static func slotRows(
        for seriesId: SeriesRecord.ID,
        in db: Database
    ) throws -> [ChapterSlot.Row] {
        let sql = """
            SELECT
                c.id AS id,
                c.\(ChapterRecord.Columns.originId.name) AS originId,
                c.\(ChapterRecord.Columns.number.name) AS number,
                c.\(ChapterRecord.Columns.title.name) AS title,
                c.\(ChapterRecord.Columns.publishedDate.name) AS publishedDate,
                c.\(ChapterRecord.Columns.progress.name) AS progress,
                c.\(ChapterRecord.Columns.language.name) AS language,
                c.\(ChapterRecord.Columns.path.name) AS path,
                c.\(ChapterRecord.Columns.slug.name) AS slug,
                o.\(OriginRecord.Columns.slug.name) AS originSlug,
                sc.\(ScanlatorRecord.Columns.name.name) AS scanlator,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug,
                src.\(SourceRecord.Columns.name.name) AS sourceName
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(BestChapterView.databaseTableName) bc ON bc.chapterId = c.id
            JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
            JOIN \(ScanlatorRecord.databaseTableName) sc ON sc.id = c.\(ChapterRecord.Columns.scanlatorId.name)
            LEFT JOIN \(SourceRecord.databaseTableName) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)
            WHERE bc.seriesId = ?
              AND bc.isVisible = 1
            ORDER BY bc.number ASC,
                     bc.languagePriority ASC,
                     bc.originPriority ASC,
                     bc.scanlatorPriority ASC,
                     bc.originId ASC,
                     bc.chapterId ASC
            """

        return try ChapterSlot.Row.fetchAll(db, sql: sql, arguments: [seriesId.rawValue])
    }
}

// MARK: - Page save

extension ReaderViewModel {
    struct Info: Sendable {
        let title: String
        let cover: URL?
        let referer: URL?
        let sourceSlug: String?
        let authors: String?
        let synopsis: String?
        let tags: [String]
        let classification: Classification?
        let publication: Publication?
    }

    enum PageSave: Equatable {
        case saved
        case failed(Failure)

        var title: String {
            switch self {
            case .saved: "Saved to Photos"
            case .failed(let failure): failure.title
            }
        }

        var message: String {
            switch self {
            case .saved: ""
            case .failed(let failure): failure.sentence
            }
        }
    }

    enum BookmarkOutcome: Equatable {
        case saved(PanelBookmarkRecord.ID)
        case failed
    }
}
