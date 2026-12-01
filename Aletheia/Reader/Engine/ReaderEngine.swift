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
    private let window: ChapterWindow
    private let chapters: [ReaderChapter]
    private let positions: [ReaderChapter.ID: Int]
    private let series: String
    private let boundaries: [ReaderChapter.ID: ReaderBoundaryInfo]

    private var navigating = false

    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var navigation: Task<Void, Never>?
    @ObservationIgnored private var destination: ReaderChapter.ID?
    @ObservationIgnored private var presenting: Task<Void, Error>?
    @ObservationIgnored private var preloads: [ReaderChapter.ID: Preload] = [:]
    @ObservationIgnored private var preloadTokens = 0
    @ObservationIgnored private var closed = false
    @ObservationIgnored private var failed: Request?

    private struct Preload {
        let token: Int
        let task: Task<Void, Never>
    }

    private enum Request {
        case open(ReaderChapter.ID, progress: Double?, page: Int?)
        case jump(ReaderChapter.ID)
        case reload(ReaderChapter.ID, discardingNeighbours: Bool)

        var chapter: ReaderChapter.ID {
            switch self {
            case .open(let id, _, _), .jump(let id), .reload(let id, _): id
            }
        }
    }

    private var resident: Set<ReaderChapter.ID> = []
    private var failures: [ReaderChapter.ID: ReaderError] = [:]

    private var completed: Set<ReaderChapter.ID> = []

    private var events: [ReaderChapter.ID: ReaderSeparatorModel.EventStatus] = [:]

    private var completable = false

    private var trackers: [ReaderSeparatorModel.Tracker] = []

    private var trackerStates: [ReaderChapter.ID: [String: ReaderSeparatorModel.Tracker.State]] =
        [:]

    @ObservationIgnored private weak var controller: ReaderController?

    private(set) var configuration: ReaderConfiguration
    private(set) var current: ReaderChapter?
    private(set) var page = 0
    private(set) var pageCount = 0
    private(set) var isLoading = false
    private(set) var isScrolling = false
    private(set) var isZoomed = false
    private(set) var isAutoScrolling = false
    private(set) var autoAdvanceProgress: Double = 1
    private(set) var error: ReaderError?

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

    var chapterList: [ReaderChapter] { chapters }

    var canGoPrevious: Bool {
        guard let current, let index = positions[current.id] else { return false }
        return index > 0
    }

    var canGoNext: Bool {
        guard let current, let index = positions[current.id] else { return false }
        return index < chapters.count - 1
    }

    init(
        chapters: [ReaderChapter],
        series: String = "",
        boundaries: [ReaderChapter.ID: ReaderBoundaryInfo] = [:],
        source: any ReaderPageSource,
        configuration: ReaderConfiguration
    ) {
        self.chapters = chapters
        self.positions = Dictionary(
            chapters.enumerated().map { ($0.element.id, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
        self.series = series
        self.boundaries = boundaries
        self.configuration = configuration
        self.window = ChapterWindow(
            source: source,
            order: chapters.map(\.id),
            limit: configuration.windowSize
        )
    }

    // MARK: Lifecycle

    var visiblePages: Set<ReaderPage> {
        controller?.visiblePages ?? []
    }

    func attach(_ controller: ReaderController) {
        self.controller = controller
        controller.setOrder(chapters.map(\.id))

        controller.onVisiblePageChanged = { [weak self] page, index, total, origin in
            self?.handleVisiblePage(page, index: index, total: total, origin: origin)
        }
        controller.onNeedsChapter = { [weak self] position in
            self?.preload(position)
        }
        controller.onSingleTap = { [weak self] point in
            self?.onSingleTap?(point)
        }
        controller.onZoomChanged = { [weak self] zoomed in
            self?.isZoomed = zoomed
        }
        controller.onScrollingChanged = { [weak self] scrolling in
            self?.isScrolling = scrolling
        }
        controller.onAutoScrollEnded = { [weak self] in
            self?.isAutoScrolling = false
            self?.autoAdvanceProgress = 1
        }
        controller.onAutoAdvanceProgress = { [weak self] progress in
            self?.autoAdvanceProgress = progress
        }
        controller.onCanContinue = { [weak self] in
            self?.canGoNext ?? false
        }
        controller.shareCaption = { [weak self] id in
            guard let self else { return nil }
            let number = chapter(id)?.number
            return (series, number.map { "Chapter \($0.formatted())" } ?? "")
        }
        controller.onSaved = { [weak self] result in
            self?.onPageSaved?(result)
        }
        controller.onBookmark = { [weak self] page, snapshot in
            self?.onBookmarkPanel?(page, snapshot)
        }
        controller.onFindText = { [weak self] page in
            self?.onFindText?(page)
        }
        controller.separatorModel = { [weak self] boundary, direction in
            self?.separator(for: boundary, direction: direction)
                ?? ReaderSeparatorModel(
                    boundary: boundary, direction: direction, destination: .caughtUp)
        }
        controller.onSeparatorReached = { [weak self] boundary, direction in
            self?.reachedBoundary(boundary, direction: direction)
        }
        controller.onSeparatorComplete = { [weak self] in
            self?.onMarkCompleted?()
        }
        controller.onSeparatorGap = { [weak self] gap in
            self?.onExplainGap?(gap)
        }
        controller.onSeparatorRetry = { [weak self] boundary in
            guard case .after(let chapter) = boundary else { return }
            self?.retryNext(after: chapter)
        }
        controller.onSeparatorRetryTracker = { [weak self] boundary, service in
            guard case .after(let chapter) = boundary else { return }
            self?.onRetryTracker?(chapter, service)
        }
    }

    func close() {
        guard !closed else { return }
        closed = true
        generation += 1
        navigation?.cancel()
        navigation = nil
        cancelPreloads()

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
            controller?.stopAutoScroll()
            isAutoScrolling = false
        }
    }

    func open(_ chapter: ReaderChapter.ID, progress: Double?, page requestedPage: Int? = nil) async {
        guard let target = self.chapter(chapter) else {
            error = .notFound(chapter)
            return
        }

        await navigate(.open(chapter, progress: progress, page: requestedPage)) { [self] mine in
            let load = try await window.load(chapter)

            try await present { [self] in
                try proceed(mine)
                await window.touch(chapter)
                try proceed(mine)

                current = target
                pageCount = load.pages.count
                page = Self.startingPage(
                    requested: requestedPage, progress: progress, of: load.pages.count)

                await controller?.apply(load.pages, for: chapter)
                resident.insert(chapter)

                controller?.scroll(to: chapter, page: page, animated: false)
            }
        }
    }

    func jump(to chapter: ReaderChapter.ID) async {
        guard let target = self.chapter(chapter) else { return }
        if navigating {
            guard target.id != destination else { return }
        } else {
            guard target.id != current?.id else { return }
        }

        await navigate(.jump(chapter)) { [self] mine in
            let load = try await window.load(chapter)

            try await present { [self] in
                try proceed(mine)
                await window.clear(keeping: chapter)
                try proceed(mine)

                let previous = current
                current = target
                pageCount = load.pages.count
                page = 0

                await controller?.clear()
                resident = []
                await controller?.apply(load.pages, for: chapter)
                resident.insert(chapter)

                controller?.scroll(to: chapter, page: 0, animated: false)

                if previous != nil {
                    onChapterChanged?(target, true)
                }
            }
        }
    }

    func reload(
        _ chapter: ReaderChapter.ID, discardingNeighbours: Bool = false, bypassingCache: Bool = false
    ) async {
        guard let target = self.chapter(chapter) else { return }

        let isCurrent = chapter == current?.id
        let restore = isCurrent ? page : 0

        await navigate(.reload(chapter, discardingNeighbours: discardingNeighbours)) {
            [self] mine in
            try await present { [self] in
                try proceed(mine)
                if discardingNeighbours {
                    await window.clear()
                    await controller?.clear()
                    resident = []
                } else {
                    await window.evict(chapter)
                    await controller?.remove(chapter)
                    resident.remove(chapter)
                }
            }

            let load = try await window.load(chapter)

            try await present { [self] in
                try proceed(mine)
                if bypassingCache { controller?.bypassCache(for: load.pages) }
                await controller?.apply(load.pages, for: chapter)
                resident.insert(chapter)
                failures[chapter] = nil

                if let evicted = load.evicted {
                    await controller?.remove(evicted)
                    resident.remove(evicted)
                }

                if isCurrent {
                    current = target
                    pageCount = load.pages.count
                    page = min(restore, max(0, load.pages.count - 1))
                    controller?.scroll(to: chapter, page: page, animated: false)
                }

                controller?.reloadSeparators()
            }
        }
    }

    func previousChapter() async {
        guard let current, let index = positions[current.id], index > 0 else { return }
        await jump(to: chapters[index - 1].id)
    }

    func nextChapter() async {
        guard let current, let index = positions[current.id], index < chapters.count - 1
        else { return }
        await jump(to: chapters[index + 1].id)
    }

    func goToPage(_ index: Int) {
        guard let current else { return }
        page = min(max(0, index), max(0, pageCount - 1))
        controller?.scroll(to: current.id, page: page, animated: false)
    }

    func advance(forward: Bool) {
        controller?.advance(by: forward ? 1 : -1)
        controller?.resetAutoAdvance()
    }

    func retry() async {
        guard let request = failed else { return }
        failed = nil
        error = nil

        switch request {
        case .open(let chapter, let progress, let page):
            await open(chapter, progress: progress, page: page)
        case .jump(let chapter):
            await jump(to: chapter)
        case .reload(let chapter, let discardingNeighbours):
            await reload(chapter, discardingNeighbours: discardingNeighbours)
        }
    }

    func drainPreloads() async {
        while let pending = preloads.values.first {
            await pending.task.value
        }
    }

    // MARK: Configuration

    func update(_ value: ReaderConfiguration) {
        configuration = value
        controller?.update(value)
    }

    // MARK: Auto-scroll

    func toggleAutoScroll() {
        if isAutoScrolling {
            controller?.stopAutoScroll()
            isAutoScrolling = false
            autoAdvanceProgress = 1
        } else {
            controller?.startAutoScroll()
            isAutoScrolling = true
        }
    }

    // MARK: Private

    private func chapter(_ id: ReaderChapter.ID) -> ReaderChapter? {
        positions[id].map { chapters[$0] }
    }

    private func proceed(_ mine: Int) throws {
        guard !closed, generation == mine else { throw CancellationError() }
    }

    private func navigate(
        _ request: Request,
        _ body: @escaping @MainActor (Int) async throws -> Void
    ) async {
        guard !closed else { return }

        let chapter = request.chapter
        generation += 1
        let mine = generation
        navigation?.cancel()
        cancelPreloads()

        destination = chapter
        navigating = true
        isLoading = true

        let task = Task { @MainActor [self] in
            do {
                try await body(mine)
                if generation == mine {
                    error = nil
                    failed = nil
                }
            } catch {
                if !closed, generation == mine, !Failure.isCancellation(error) {
                    AppLog.shared.log("chapter \(chapter) load failed - \(error)", category: .reader)
                    self.error = Self.reason(from: error, chapter: chapter)
                    failed = request
                }
            }

            guard !closed, generation == mine else { return }
            navigating = false
            destination = nil
            isLoading = false

            if failed == nil, let current { onPageChanged?(current, page, pageCount) }

            preload(.end)
            preload(.start)
        }
        navigation = task
        await task.value
    }

    private func present(_ body: @escaping @MainActor () async throws -> Void) async throws {
        let previous = presenting
        let task = Task { @MainActor in
            _ = await previous?.result
            try await body()
        }
        presenting = task
        try await task.value
    }

    private func cancelPreloads() {
        preloads.values.forEach { $0.task.cancel() }
        preloads.removeAll()
    }

    private func handleVisiblePage(
        _ visible: ReaderPage, index: Int, total: Int, origin: ReaderController.Origin
    ) {
        guard !closed, !navigating else { return }

        page = index
        pageCount = total

        guard let chapter = chapter(visible.chapter) else { return }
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

    // MARK: Boundaries

    func separator(
        for boundary: ReaderBoundary,
        direction: ReadingDirection
    ) -> ReaderSeparatorModel {
        switch boundary {
        case .start:
            return ReaderSeparatorModel(
                boundary: boundary,
                direction: direction,
                destination: .startOfSeries
            )

        case .after(let id):
            let info = boundaries[id] ?? .none
            let terminal = chapter(id).map {
                ReaderSeparatorModel.Terminal(number: $0.number, title: $0.title)
            }

            let model = ReaderSeparatorModel(
                boundary: boundary,
                direction: direction,
                terminal: terminal,
                continuity: info.continuity,
                gap: info.gap,
                destination: destination(after: id),
                event: events[id],
                crossed: completed.contains(id),
                completable: completable,
                trackers: trackerRows(for: id)
            )

            #if DEBUG
            return DemoSeparator.staged(model)
            #else
            return model
            #endif
        }
    }

    func setCompletable(_ value: Bool) {
        guard completable != value else { return }
        completable = value
        controller?.reloadSeparators()
    }

    func setEvent(_ status: ReaderSeparatorModel.EventStatus?, for chapter: ReaderChapter.ID) {
        guard events[chapter] != status else { return }
        events[chapter] = status
        controller?.reloadSeparators()
    }

    func setTrackers(_ value: [ReaderSeparatorModel.Tracker]) {
        guard trackers != value else { return }
        trackers = value
        controller?.reloadSeparators()
    }

    func setTrackerState(
        _ state: ReaderSeparatorModel.Tracker.State,
        for chapter: ReaderChapter.ID,
        service: String
    ) {
        guard trackerStates[chapter]?[service] != state else { return }
        trackerStates[chapter, default: [:]][service] = state
        controller?.reloadSeparators()
    }

    private func trackerRows(for chapter: ReaderChapter.ID) -> [ReaderSeparatorModel.Tracker] {
        guard !trackers.isEmpty else { return [] }

        let states = trackerStates[chapter] ?? [:]
        return trackers.map { row in
            var resolved = row
            resolved.state = states[row.id] ?? .queued
            return resolved
        }
    }

    private func destination(after id: ReaderChapter.ID) -> ReaderSeparatorModel.Destination {
        guard let slot = positions[id], slot < chapters.count - 1 else { return .caughtUp }

        let next = chapters[slot + 1]

        if let failure = failures[next.id] { return .failed(failure) }
        if resident.contains(next.id) {
            return .chapter(number: next.number, title: next.title)
        }
        return .loading(number: next.number)
    }

    private func reachedBoundary(_ boundary: ReaderBoundary, direction: ReadingDirection) {
        guard !closed else { return }

        if case .after(let id) = boundary,
            direction == .forward,
            completed.insert(id).inserted,
            let chapter = chapter(id)
        {
            controller?.reloadSeparators()
            onChapterFinished?(chapter, controller?.pageCount(for: id) ?? 0)
        }

        preload(direction == .forward ? .end : .start)
    }

    func retryNext(after id: ReaderChapter.ID) {
        guard let slot = positions[id], slot < chapters.count - 1 else { return }

        failures[chapters[slot + 1].id] = nil
        controller?.reloadSeparators()
        preload(.end)
    }

    private func preload(_ position: ReaderController.Position) {
        guard !closed, !navigating else { return }
        guard let current, let index = positions[current.id] else { return }

        let target: ReaderChapter?
        switch position {
        case .end: target = index < chapters.count - 1 ? chapters[index + 1] : nil
        case .start: target = index > 0 ? chapters[index - 1] : nil
        }

        guard let target, preloads[target.id] == nil, !resident.contains(target.id) else {
            return
        }

        let mine = generation
        preloadTokens += 1
        let token = preloadTokens

        let task = Task { @MainActor [self] in
            defer {
                if preloads[target.id]?.token == token { preloads[target.id] = nil }
            }

            do {
                let load = try await window.load(target.id)
                try await present { [self] in
                    try proceed(mine)
                    guard !resident.contains(target.id) else { return }

                    await controller?.apply(load.pages, for: target.id)
                    resident.insert(target.id)
                    failures[target.id] = nil
                    if let evicted = load.evicted {
                        await controller?.remove(evicted)
                        resident.remove(evicted)
                    }
                    controller?.reloadSeparators()
                }
            } catch {
                guard !closed, generation == mine, !Failure.isCancellation(error) else { return }
                failures[target.id] = Self.reason(from: error, chapter: target.id)
                controller?.reloadSeparators()
                AppLog.shared.log(
                    "chapter \(target.id) preload failed - \(error)", category: .reader)
            }
        }
        preloads[target.id] = Preload(token: token, task: task)
    }

    private static func reason(from error: Error, chapter: ReaderChapter.ID) -> ReaderError {
        if let error = error as? ReaderError { return error }
        if let error = error as? NetworkError, case .offline = error { return .offline(chapter) }
        return .fetchFailed(chapter, reason: Failure(error, fallback: "Something went wrong loading this chapter.").sentence)
    }

    static func startingPage(progress: Double?, of total: Int) -> Int {
        guard let progress, progress > 0, progress < 1, total > 0 else { return 0 }
        let page = Int((progress * Double(total)).rounded(.down)) - 1
        return min(max(0, page), total - 1)
    }

    static func startingPage(requested: Int?, progress: Double?, of total: Int) -> Int {
        guard let requested else { return startingPage(progress: progress, of: total) }
        return min(max(0, requested), max(0, total - 1))
    }
}
