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
    private let assets: Compositor.Assets
    private let downloads: Compositor.Downloads?
    private let settings: ReaderSettings
    private let now: () -> Date

    private let progress: ReadingProgress
    private let session: ReadingSession
    private let trackers: ReaderTrackers
    private let bookmarks: ReaderBookmarks
    private let work = ReaderWriteQueue()

    let translation = TranslationStore()
    let sources: ReaderSources
    let tapZones: ReaderTapZoneState

    private(set) var engine: ReaderEngine?
    private(set) var failure: Failure?

    var isOverlayVisible = true
    var isShowingTapZones = false
    @ObservationIgnored var surfaceFrame: CGRect = .zero

    @ObservationIgnored private var titles: [ChapterRecord.ID: String] = [:]
    @ObservationIgnored private(set) var seriesTitle = ""

    var explainingGap: ReaderSeparatorModel.Gap?

    @ObservationIgnored var onFindText: ((ReaderPage) -> Void)?

    var pageSave: PageSave?
    var bookmarkOutcome: BookmarkOutcome?
    private(set) var incognitoMode: IncognitoMode

    @ObservationIgnored private var completable = false {
        didSet { engine?.setCompletable(completable) }
    }

    @ObservationIgnored private var closed = false
    @ObservationIgnored private var loading = false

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
        self.assets = assets
        self.downloads = downloads
        self.settings = settings
        self.now = now
        self.incognitoMode = settings.incognitoMode
        self.tapZones = ReaderTapZoneState(settings: settings)

        let progress = ReadingProgress(database: database, seriesId: seriesId, now: now)
        self.progress = progress
        self.session = ReadingSession(database: database, seriesId: seriesId, now: now)
        self.trackers = ReaderTrackers(
            database: database, seriesId: seriesId, service: trackers, progress: progress)
        self.bookmarks = ReaderBookmarks(database: database, assets: assets, seriesId: seriesId)
        self.sources = ReaderSources(database: database, registry: registry, seriesId: seriesId)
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
                try ReaderQueries.opening(for: seriesId, tapped: startingChapter, in: db)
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
            trackers.load(snapshot.trackers)
            sources.remember(loaded)
            progress.remember(loaded)
            for chapter in loaded {
                titles[ChapterRecord.ID(rawValue: chapter.id)] = chapter.title
            }

            let engine = ReaderEngine(
                chapters: loaded.map {
                    ReaderChapter(id: $0.id, number: $0.number, title: $0.title)
                },
                series: seriesTitle,
                boundaries: ReaderQueries.boundaries(across: loaded),
                source: SeriesPageSource(
                    database: database, registry: registry, fill: sources.fill),
                configuration: ReaderConfiguration(
                    settings: settings,
                    mode: snapshot.orientation.resolved(tags: snapshot.tags)
                )
            )
            engine.host = self
            self.engine = engine
            trackers.attach(engine)
            engine.setCompletable(completable)
            trackers.applyDefaults(mode: incognitoMode)
            trackers.watch()
            session.begin(mode: incognitoMode)

            let progress = self.progress.progress(of: ChapterRecord.ID(rawValue: snapshot.opening))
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
        tapZones.cancel()
        trackers.stop()
        engine?.close()
        await commit()
        downloads?.deleteAfterReading(series: seriesId, finished: Array(progress.finished))
    }

    private func commit() async {
        await work.commit { [self] in
            await flush()
            await endSession()
        }
    }

    func drainWork() async { await work.drain() }

    // MARK: Info

    func info() async -> Info? {
        #if DEBUG
            do { try await DemoMode.park("reader-info") } catch { return nil }
        #endif

        return try? await database.reader.read { [seriesId, assets] db in
            try ReaderQueries.info(for: seriesId, assets: assets, in: db)
        }
    }

    // MARK: Scene lifecycle

    func background() async {
        await commit()
    }

    func foreground() async {
        await work.committed()
        guard !closed, engine != nil, incognitoMode != .strict, !session.isOpen else { return }
        session.restart(from: progress.pages, mode: incognitoMode)
    }

    // MARK: Sources

    func slot(for number: Double?) -> ChapterSlot? { sources.slot(for: number) }
    func activeRow(for chapter: ReaderChapter.ID) -> ChapterRecord.ID {
        sources.activeRow(for: chapter)
    }

    func swap(to option: ChapterSlot.Option, for chapter: ReaderChapter.ID) async {
        guard let engine, await sources.swap(to: option, for: chapter) else { return }

        translation.clear()
        await engine.reload(chapter)
    }

    func reloadCurrentChapter() async {
        guard let engine, let chapter = engine.current?.id else { return }

        translation.clear()
        await engine.reload(chapter, discardingNeighbours: true, bypassingCache: true)
    }

    func loadSlots() async {
        await sources.loadSlots { await flush() }
    }

    // MARK: Settings

    func setIncognitoMode(_ mode: IncognitoMode) async {
        guard mode != incognitoMode else { return }

        await drainWork()
        if incognitoMode.savesProgress { await flush() }
        await endSession()

        progress.restart()
        incognitoMode = mode
        settings.incognitoMode = mode
        trackers.applyDefaults(mode: mode)
        session.restart(from: progress.pages, mode: mode)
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

    func setDim(_ value: Double) { apply(\.dim, value) { settings.dim = $0 } }
    func setGrayscale(_ value: Bool) { apply(\.grayscale, value) { settings.grayscale = $0 } }
    func setWarmth(_ value: Double) { apply(\.warmth, value) { settings.warmth = $0 } }
    func setKeepScreenOn(_ value: Bool) {
        apply(\.keepScreenOn, value) { settings.keepScreenOn = $0 }
    }
    func setChromeTint(_ value: Double) { apply(\.chromeTint, value) { settings.chromeTint = $0 } }
    func setPrefetchCount(_ value: Int) {
        apply(\.prefetchCount, value) { settings.prefetchCount = $0 }
    }

    func setHorizontalPadding(_ value: CGFloat) {
        apply(\.horizontalPadding, value) { settings.horizontalPadding = $0 }
    }

    func setAutoScrollSpeed(_ value: CGFloat) {
        apply(\.autoScrollSpeed, value) { settings.autoScrollSpeed = $0 }
    }

    func setAutoAdvanceInterval(_ value: TimeInterval) {
        apply(\.autoAdvanceInterval, value) { settings.autoAdvanceInterval = $0 }
    }

    private func apply<Value>(
        _ field: WritableKeyPath<ReaderConfiguration, Value>,
        _ value: Value,
        persist: (Value) -> Void
    ) {
        guard var configuration = engine?.configuration else { return }
        configuration[keyPath: field] = value
        persist(value)
        engine?.update(configuration)
    }

    // MARK: Tap zones

    var tapZonesReversed: Bool {
        tapZones.reversed(for: engine?.configuration.mode)
    }

    var isReadingRightToLeft: Bool {
        engine?.configuration.mode.isRightToLeft ?? false
    }

    func setTapZone(_ layout: ReaderTapZones.Layout) {
        if tapZones.set(layout) { flashTapZones() }
    }

    func setTapZonesReversed(_ value: Bool) {
        if tapZones.setReversed(value, rightToLeft: isReadingRightToLeft) { flashTapZones() }
    }

    func flashTapZones() {
        guard !closed else { return }
        tapZones.flash()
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
            layout: tapZones.layout,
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

    // MARK: Engine callbacks

    func track(chapter: ReaderChapter, page: Int, total: Int) {
        let id = ChapterRecord.ID(rawValue: chapter.id)
        session.enter(id, page: page)
        progress.reach(id, page: page, total: total)

        work.enqueue { [weak self] in await self?.save(id, throttled: true) }
    }

    func complete(_ chapter: ReaderChapter, pages: Int) async {
        guard progress.finish(chapter, pages: pages) else { return }

        await save(ChapterRecord.ID(rawValue: chapter.id), throttled: false)
        await record(chapter)
    }

    private func record(_ chapter: ReaderChapter) async {
        guard incognitoMode.updatesTrackers else {
            engine?.setEvent(nil, for: chapter.id)
            trackers.pause(on: chapter.id)
            return
        }

        let recordsActivity = incognitoMode.recordsActivity
        engine?.setEvent(recordsActivity ? .recording : nil, for: chapter.id)
        let links = await session.record(chapter, title: seriesTitle, mode: incognitoMode)
        engine?.setEvent(links != nil && recordsActivity ? .recorded : nil, for: chapter.id)

        guard let links else { return }
        trackers.mark(chapter, links: links)
    }

    private func bookmarkPanel(_ page: ReaderPage, snapshot: UIImage?) async {
        let id = ChapterRecord.ID(rawValue: page.chapter)
        bookmarkOutcome = await bookmarks.save(
            page,
            snapshot: snapshot,
            number: progress.number(of: id),
            title: titles[id],
            seriesTitle: seriesTitle
        )
    }

    func setBookmarkNote(_ note: String, for id: PanelBookmarkRecord.ID) async {
        await bookmarks.setNote(note, for: id)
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

    // MARK: Progress

    private func save(_ id: ChapterRecord.ID, throttled: Bool) async {
        await progress.save(id, throttled: throttled, mode: incognitoMode)
    }

    private func flush() async {
        for id in progress.chapters {
            await save(id, throttled: false)
        }
    }

    private func endSession() async {
        await session.end(pages: progress.pages, title: seriesTitle, mode: incognitoMode)
    }
}

// MARK: - Engine events

extension ReaderViewModel: ReaderEngineEvents {
    func pageChanged(_ chapter: ReaderChapter, page: Int, total: Int) {
        track(chapter: chapter, page: page, total: total)
    }

    func chapterChanged(_ chapter: ReaderChapter, explicit: Bool) {
        work.enqueue { [weak self] in await self?.flush() }

        translation.clear()

        AccessibilityNotification.Announcement(
            String(localized: "Chapter \(ReadingFormat.number(chapter.number))")
        ).post()
    }

    func chapterFinished(_ chapter: ReaderChapter, pages: Int) {
        work.enqueue { [weak self] in await self?.complete(chapter, pages: pages) }
    }

    func tapped(at point: CGPoint) {
        handleTap(at: point)
    }

    func completeRequested() {
        work.enqueue { [weak self] in await self?.markCompleted() }
    }

    func gapExplained(_ gap: ReaderSeparatorModel.Gap) {
        explainingGap = .init(
            from: gap.from,
            to: gap.to,
            count: gap.count,
            sources: sources.names
        )
    }

    func pageSaved(_ result: Result<Void, Error>) {
        switch result {
        case .success:
            pageSave = .saved

        case .failure(let error):
            pageSave = .failed(Failure(error, fallback: "Couldn't Save Page"))
        }
    }

    func trackerRetried(_ service: String, on chapter: ReaderChapter.ID) {
        trackers.retry(service, on: chapter, mode: incognitoMode)
    }

    func panelBookmarked(_ page: ReaderPage, snapshot: UIImage?) {
        work.enqueue { [weak self] in await self?.bookmarkPanel(page, snapshot: snapshot) }
    }

    func textFindRequested(on page: ReaderPage) {
        onFindText?(page)
    }
}
