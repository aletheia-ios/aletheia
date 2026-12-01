//
//  ReaderEngine.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class ReaderEngine {
    let order: ChapterOrder
    let series: String
    let runner: NavigationRunner
    let preloader: NeighbourPreloader
    var board: SeparatorBoard
    private let window: ChapterWindow

    @ObservationIgnored private(set) weak var canvas: (any ReaderCanvas)?

    private(set) var configuration: ReaderConfiguration
    private(set) var current: ReaderChapter?
    private(set) var page = 0
    private(set) var pageCount = 0
    var isLoading = false
    var isZoomed = false
    var isAutoScrolling = false
    var autoAdvanceProgress: Double = 1
    var error: ReaderError?

    var onChapterChanged: ((ReaderChapter, Bool) -> Void)?
    var onPageChanged: ((ReaderChapter, Int, Int) -> Void)?
    var onChapterFinished: ((ReaderChapter, Int) -> Void)?
    var onSingleTap: ((CGPoint) -> Void)?
    var onMarkCompleted: (() -> Void)?
    var onExplainGap: ((ReaderSeparatorModel.Gap) -> Void)?
    var onPageSaved: ((Result<Void, Error>) -> Void)?
    var onRetryTracker: ((ReaderChapter.ID, String) -> Void)?
    var onBookmarkPanel: ((ReaderPage, UIImage?) -> Void)?
    var onFindText: ((ReaderPage) -> Void)?

    var chapterList: [ReaderChapter] { order.chapters }

    var canGoPrevious: Bool { current.flatMap { order.neighbour(of: $0.id, .backward) } != nil }

    var canGoNext: Bool { current.flatMap { order.neighbour(of: $0.id, .forward) } != nil }

    init(
        chapters: [ReaderChapter],
        series: String = "",
        boundaries: [ReaderChapter.ID: ReaderBoundaryInfo] = [:],
        source: any ReaderPageSource,
        configuration: ReaderConfiguration
    ) {
        let order = ChapterOrder(chapters)
        let window = ChapterWindow(source: source, order: order.ids, limit: configuration.windowSize)
        let runner = NavigationRunner()
        self.order = order
        self.series = series
        self.runner = runner
        self.preloader = NeighbourPreloader(window: window, order: order, runner: runner)
        self.board = SeparatorBoard(order: order, boundaries: boundaries)
        self.window = window
        self.configuration = configuration
        runner.engine = self
    }

    // MARK: Lifecycle

    var visiblePages: Set<ReaderPage> { canvas?.visiblePages ?? [] }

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

        onChapterChanged = nil
        onPageChanged = nil
        onChapterFinished = nil
        onSingleTap = nil
        onMarkCompleted = nil
        onExplainGap = nil
        onPageSaved = nil
        onRetryTracker = nil
        onBookmarkPanel = nil
        onFindText = nil

        if isAutoScrolling {
            canvas?.stopAutoScroll()
            isAutoScrolling = false
        }
    }

    func open(_ chapter: ReaderChapter.ID, progress: Double?, page requestedPage: Int? = nil) async {
        guard let target = order.chapter(chapter) else {
            error = .notFound(chapter)
            return
        }

        await runner.navigate(.open(chapter, progress: progress, page: requestedPage)) { [self] mine in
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
                preloader.residency.insert(chapter)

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
                preloader.residency.removeAll()
                await canvas?.apply(load.pages, for: chapter)
                preloader.residency.insert(chapter)

                canvas?.scroll(to: chapter, page: 0, animated: false)

                if previous != nil {
                    onChapterChanged?(target, true)
                }
            }
        }
    }

    func reload(
        _ chapter: ReaderChapter.ID, discardingNeighbours: Bool = false, bypassingCache: Bool = false
    ) async {
        guard let target = order.chapter(chapter) else { return }

        let isCurrent = chapter == current?.id
        let restore = isCurrent ? page : 0

        await runner.navigate(.reload(chapter, discardingNeighbours: discardingNeighbours)) {
            [self] mine in
            try await runner.present { [self] in
                try runner.proceed(mine)
                if discardingNeighbours {
                    await window.clear()
                    await canvas?.clear()
                    preloader.residency.removeAll()
                } else {
                    await window.evict(chapter)
                    await canvas?.remove(chapter)
                    preloader.residency.remove(chapter)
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

    func drainPreloads() async {
        await preloader.drain()
    }

    func retryNext(after id: ReaderChapter.ID) {
        preloader.retryNext(after: id, from: current)
    }

    // MARK: Configuration

    func update(_ value: ReaderConfiguration) {
        configuration = value
        canvas?.update(value)
    }

    // MARK: Auto-scroll

    func toggleAutoScroll() {
        if isAutoScrolling {
            canvas?.stopAutoScroll()
            isAutoScrolling = false
            autoAdvanceProgress = 1
        } else {
            canvas?.startAutoScroll()
            isAutoScrolling = true
        }
    }

    // MARK: Boundaries

    func separator(for boundary: ReaderBoundary, direction: ReadingDirection) -> ReaderSeparatorModel {
        board.separator(for: boundary, direction: direction, residency: preloader.residency)
    }

    func setCompletable(_ value: Bool) {
        if board.setCompletable(value) { canvas?.reloadSeparators() }
    }

    func setEvent(_ status: ReaderSeparatorModel.EventStatus?, for chapter: ReaderChapter.ID) {
        if board.setEvent(status, for: chapter) { canvas?.reloadSeparators() }
    }

    func setTrackers(_ value: [ReaderSeparatorModel.Tracker]) {
        if board.setTrackers(value) { canvas?.reloadSeparators() }
    }

    func setTrackerState(
        _ state: ReaderSeparatorModel.Tracker.State, for chapter: ReaderChapter.ID, service: String
    ) {
        if board.setTrackerState(state, for: chapter, service: service) { canvas?.reloadSeparators() }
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

    // MARK: Canvas events

    func visiblePageChanged(
        _ visible: ReaderPage, index: Int, total: Int, origin: ReaderController.Origin
    ) {
        guard !runner.closed, !runner.navigating else { return }

        page = index
        pageCount = total

        guard let chapter = order.chapter(visible.chapter) else { return }
        onPageChanged?(chapter, index, total)

        guard chapter.id != current?.id else { return }
        guard origin == .reading else { return }

        let hadChapter = current != nil
        current = chapter

        Task { await window.touch(chapter.id) }

        if hadChapter {
            onChapterChanged?(chapter, false)
        }
    }
}
