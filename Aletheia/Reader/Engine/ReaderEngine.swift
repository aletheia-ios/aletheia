//
//  ReaderEngine.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import Kingfisher
import Observation
import UIKit

@MainActor
@Observable
final class ReaderEngine {
    private let order: ChapterOrder
    private let series: String
    private let window: ChapterWindow
    private let runner: NavigationRunner
    private let preloader: NeighbourPreloader
    private var board: SeparatorBoard
    @ObservationIgnored private let images: ImageCache
    @ObservationIgnored private var landing = ReaderImage.Landing()

    @ObservationIgnored private weak var canvas: (any ReaderCanvas)?
    @ObservationIgnored weak var host: (any ReaderEngineEvents)?

    private(set) var configuration: ReaderConfiguration
    private(set) var current: ReaderChapter?
    private(set) var page = 0
    private(set) var pageCount = 0
    private(set) var isLoading = false
    private(set) var isZoomed = false
    private(set) var isAutoScrolling = false
    private(set) var autoAdvanceProgress: Double = 1
    private(set) var error: ReaderError?

    var chapterList: [ReaderChapter] { order.chapters }

    var canGoPrevious: Bool { current.flatMap { order.neighbour(of: $0.id, .backward) } != nil }

    var canGoNext: Bool { current.flatMap { order.neighbour(of: $0.id, .forward) } != nil }

    init(
        chapters: [ReaderChapter],
        series: String = "",
        boundaries: [ReaderChapter.ID: ReaderBoundaryInfo] = [:],
        source: any ReaderPageSource,
        configuration: ReaderConfiguration,
        images: ImageCache = ReaderImage.cache
    ) {
        let order = ChapterOrder(chapters)
        let window = ChapterWindow(
            source: source, order: order.ids, limit: configuration.windowSize)
        let runner = NavigationRunner()
        self.order = order
        self.series = series
        self.window = window
        self.runner = runner
        self.preloader = NeighbourPreloader(window: window, order: order, runner: runner)
        self.board = SeparatorBoard(order: order, boundaries: boundaries)
        self.images = images
        self.configuration = configuration
        runner.host = self
    }

    // MARK: Lifecycle

    var visiblePages: Set<ReaderPage> { canvas?.visiblePages ?? [] }

    private func rememberLanding() {
        let visible = canvas?.landing
        if let visible, !visible.urls.isEmpty { landing = visible }
    }

    func attach(_ controller: ReaderController) {
        attach(canvas: controller)
        controller.events = self
    }

    func attach(canvas: any ReaderCanvas) {
        self.canvas = canvas
        preloader.canvas = canvas
        canvas.setOrder(order.ids)
    }

    func close() {
        guard !runner.closed else { return }
        runner.close()
        preloader.cancel()
        canvas?.stopLoading()
        rememberLanding()
        ReaderImage.release(keeping: landing, in: images)
        host = nil

        if isAutoScrolling { endAutoScroll() }
    }

    func open(_ chapter: ReaderChapter.ID, progress: Double?, page requestedPage: Int? = nil) async
    {
        guard let target = order.chapter(chapter) else {
            error = .notFound(chapter)
            return
        }

        await runner.navigate(.open(chapter, progress: progress, page: requestedPage)) {
            [self] mine in
            let load = try await window.load(chapter)

            try await runner.present { [self] in
                try runner.proceed(mine)
                await window.touch(chapter)
                try runner.proceed(mine)

                current = target
                pageCount = load.pages.count
                page = Self.startingPage(
                    requested: requestedPage, progress: progress, of: load.pages.count)

                await canvas?.apply(load.pages, for: chapter)
                preloader.admit(chapter)

                canvas?.scroll(to: chapter, page: page, animated: false)
            }
        }
    }

    func jump(to chapter: ReaderChapter.ID) async {
        guard let target = order.chapter(chapter) else { return }
        if runner.navigating {
            guard target.id != runner.destination else { return }
        } else {
            guard target.id != current?.id else { return }
        }

        await runner.navigate(.jump(chapter)) { [self] mine in
            let load = try await window.load(chapter)

            try await runner.present { [self] in
                try runner.proceed(mine)
                await window.clear(keeping: chapter)
                try runner.proceed(mine)

                let previous = current
                current = target
                pageCount = load.pages.count
                page = 0

                await canvas?.clear()
                preloader.reset()
                await canvas?.apply(load.pages, for: chapter)
                preloader.admit(chapter)

                canvas?.scroll(to: chapter, page: 0, animated: false)

                if previous != nil {
                    host?.chapterChanged(target, explicit: true)
                }
            }
        }
    }

    func reload(
        _ chapter: ReaderChapter.ID, discardingNeighbours: Bool = false,
        bypassingCache: Bool = false
    ) async {
        guard let target = order.chapter(chapter) else { return }

        let isCurrent = chapter == current?.id
        let restore = isCurrent ? page : 0

        await runner.navigate(
            .reload(
                chapter, discardingNeighbours: discardingNeighbours, bypassingCache: bypassingCache)
        ) {
            [self] mine in
            try await runner.present { [self] in
                try runner.proceed(mine)
                if discardingNeighbours {
                    await window.clear()
                    await canvas?.clear()
                    preloader.reset()
                } else {
                    await window.evict(chapter)
                    await canvas?.remove(chapter)
                    preloader.evict(chapter)
                }
            }

            let load = try await window.load(chapter)

            try await runner.present { [self] in
                try runner.proceed(mine)
                if bypassingCache { canvas?.bypassCache(for: load.pages) }
                await preloader.land(load, for: chapter)

                if isCurrent {
                    current = target
                    pageCount = load.pages.count
                    page = ChapterOrder.clamp(restore, count: load.pages.count)
                    canvas?.scroll(to: chapter, page: page, animated: false)
                }

                canvas?.reloadSeparators()
            }
        }
    }

    func previousChapter() async {
        guard let current, let previous = order.neighbour(of: current.id, .backward) else { return }
        await jump(to: previous.id)
    }

    func nextChapter() async {
        guard let current, let next = order.neighbour(of: current.id, .forward) else { return }
        await jump(to: next.id)
    }

    func goToPage(_ index: Int) {
        guard let current else { return }
        page = ChapterOrder.clamp(index, count: pageCount)
        canvas?.scroll(to: current.id, page: page, animated: false)
    }

    func advance(forward: Bool) {
        canvas?.advance(by: forward ? 1 : -1)
        canvas?.resetAutoAdvance()
    }

    func retry() async {
        guard runner.hasFailed else { return }
        error = nil
        await runner.retry()
    }

    func drainPreloads() async { await preloader.drain() }

    func retryNext(after id: ReaderChapter.ID) { preloader.retryNext(after: id, from: current) }

    // MARK: Configuration

    func update(_ value: ReaderConfiguration) {
        configuration = value
        canvas?.update(value)
    }

    // MARK: Auto-scroll

    func toggleAutoScroll() {
        if isAutoScrolling {
            endAutoScroll()
        } else {
            canvas?.startAutoScroll()
            isAutoScrolling = true
        }
    }

    private func endAutoScroll() {
        canvas?.stopAutoScroll()
        isAutoScrolling = false
        autoAdvanceProgress = 1
    }

    // MARK: Boundaries

    func separator(for boundary: ReaderBoundary, direction: ReadingDirection)
        -> ReaderSeparatorModel
    {
        board.separator(for: boundary, direction: direction, residency: preloader.residency)
    }

    func setCompletable(_ value: Bool) {
        if board.setCompletable(value) { canvas?.reloadSeparators() }
    }

    static func startingPage(progress: Double?, of total: Int) -> Int {
        guard let progress, progress > 0, progress < 1, total > 0 else { return 0 }
        let page = Int((progress * Double(total)).rounded(.down)) - 1
        return ChapterOrder.clamp(page, count: total)
    }

    static func startingPage(requested: Int?, progress: Double?, of total: Int) -> Int {
        guard let requested else { return startingPage(progress: progress, of: total) }
        return ChapterOrder.clamp(requested, count: total)
    }
}

// MARK: - SeparatorStatus

extension ReaderEngine: SeparatorStatus {
    func setEvent(_ status: ReaderSeparatorModel.EventStatus?, for chapter: ReaderChapter.ID) {
        if board.setEvent(status, for: chapter) { canvas?.reloadSeparators() }
    }

    func setTrackers(_ value: [ReaderSeparatorModel.Tracker]) {
        if board.setTrackers(value) { canvas?.reloadSeparators() }
    }

    func setTrackerState(
        _ state: ReaderSeparatorModel.Tracker.State, for chapter: ReaderChapter.ID, service: String
    ) {
        if board.setTrackerState(state, for: chapter, service: service) {
            canvas?.reloadSeparators()
        }
    }
}

// MARK: - NavigationHost

extension ReaderEngine: NavigationHost {
    func navigationBegan() {
        preloader.cancel()
        isLoading = true
    }

    func navigationSucceeded() { error = nil }

    func navigationFailed(_ reason: ReaderError) { error = reason }

    func navigationEnded(failed: Bool) {
        isLoading = false

        if !failed, let current { host?.pageChanged(current, page: page, total: pageCount) }

        preloader.request(.end, from: current)
        preloader.request(.start, from: current)
    }

    func replay(_ request: NavigationRunner.Request) async {
        switch request {
        case .open(let chapter, let progress, let page):
            await open(chapter, progress: progress, page: page)
        case .jump(let chapter):
            await jump(to: chapter)
        case .reload(let chapter, let discardingNeighbours, let bypassingCache):
            await reload(
                chapter, discardingNeighbours: discardingNeighbours, bypassingCache: bypassingCache)
        }
    }
}

// MARK: - ReaderControllerEvents

extension ReaderEngine: ReaderControllerEvents {
    func visiblePageChanged(
        _ visible: ReaderPage, index: Int, total: Int, origin: ReaderController.Origin
    ) {
        guard !runner.closed, !runner.navigating else { return }
        rememberLanding()

        page = index
        pageCount = total

        guard let chapter = order.chapter(visible.chapter) else { return }
        host?.pageChanged(chapter, page: index, total: total)

        guard chapter.id != current?.id else { return }
        guard origin == .reading else { return }

        let hadChapter = current != nil
        current = chapter

        Task { await window.touch(chapter.id) }

        if hadChapter {
            host?.chapterChanged(chapter, explicit: false)
        }
    }

    func needsChapter(at position: ReaderController.Position) {
        preloader.request(position, from: current)
    }

    func singleTap(at point: CGPoint) { host?.tapped(at: point) }

    func zoomChanged(_ zoomed: Bool) { isZoomed = zoomed }

    func autoScrollEnded() {
        isAutoScrolling = false
        autoAdvanceProgress = 1
    }

    func autoAdvanceProgressed(_ progress: Double) { autoAdvanceProgress = progress }

    func canContinue() -> Bool { canGoNext }

    func shareCaption(for id: ReaderChapter.ID) -> (title: String, subtitle: String)? {
        let number = order.chapter(id)?.number
        return (series, number.map { ReadingFormat.chapter($0) } ?? "")
    }

    func pageSaved(_ result: Result<Void, Error>) { host?.pageSaved(result) }

    func bookmark(_ page: ReaderPage, snapshot: UIImage?) {
        host?.panelBookmarked(page, snapshot: snapshot)
    }

    func findText(on page: ReaderPage) { host?.textFindRequested(on: page) }

    func separatorReached(_ boundary: ReaderBoundary, direction: ReadingDirection) {
        guard !runner.closed else { return }

        if case .after(let id) = boundary,
            direction == .forward,
            board.cross(id),
            let chapter = order.chapter(id)
        {
            canvas?.reloadSeparators()
            host?.chapterFinished(chapter, pages: canvas?.pageCount(for: id) ?? 0)
        }

        preloader.request(direction == .forward ? .end : .start, from: current)
    }

    func separatorRetry(_ boundary: ReaderBoundary) {
        guard case .after(let chapter) = boundary else { return }
        retryNext(after: chapter)
    }

    func separatorRetryTracker(_ boundary: ReaderBoundary, service: String) {
        guard case .after(let chapter) = boundary else { return }
        host?.trackerRetried(service, on: chapter)
    }

    func separatorComplete() { host?.completeRequested() }

    func separatorGap(_ gap: ReaderSeparatorModel.Gap) { host?.gapExplained(gap) }
}
