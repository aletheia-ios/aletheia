//
//  ReaderEngineTests.swift
//  Tests
//
//  Created by Angelo Carasig on 17/9/2026.
//

import Testing

@testable import Aletheia

@MainActor
@Suite("ReaderEngine")
struct ReaderEngineTests {
    private let events = RecordingEngineEvents()

    @Test(arguments: [(7, 7), (-2, 0), (40, 19)])
    func requestedPage(requested: Int, expected: Int) {
        let page = ReaderEngine.startingPage(requested: requested, progress: 0.5, of: 20)

        #expect(page == expected)
    }

    @Test
    func progressFallback() {
        let page = ReaderEngine.startingPage(requested: nil, progress: 0.5, of: 20)

        #expect(page == ReaderEngine.startingPage(progress: 0.5, of: 20))
    }

    @Test(arguments: [(Double?.none, 0), (0.0, 0), (0.25, 4), (0.5, 9), (1.0, 0)])
    func progressPage(progress: Double?, expected: Int) {
        let page = ReaderEngine.startingPage(progress: progress, of: 20)

        #expect(page == expected)
    }

    @Test
    func emptyChapter() {
        let page = ReaderEngine.startingPage(requested: 5, progress: 0.5, of: 0)

        #expect(page == 0)
    }

    private func engine(_ ids: [ReaderChapter.ID], pages: Int = 5) -> ReaderEngine {
        let engine = ReaderEngine(
            chapters: ids.map { ReaderChapter(id: $0, number: Double($0), title: "") },
            source: FakePages(count: pages),
            configuration: ReaderConfiguration())
        engine.host = events
        return engine
    }

    @Test
    func openMissing() async {
        let engine = engine([1, 2])

        await engine.open(9, progress: nil)

        #expect(engine.error == .notFound(9))
        #expect(engine.current == nil)
    }

    @Test
    func openResumes() async {
        let engine = engine([1, 2], pages: 10)

        await engine.open(2, progress: 0.5)

        #expect(engine.current?.id == 2)
        #expect(engine.page == 4)
        #expect(engine.pageCount == 10)
        #expect(engine.error == nil)
        #expect(!engine.isLoading)
    }

    @Test
    func openReportsLanding() async {
        let engine = engine([1, 2], pages: 10)
        var reports: [(ReaderChapter.ID, Int, Int)] = []
        events.onPageChanged = { chapter, page, total in reports.append((chapter.id, page, total)) }

        await engine.open(2, progress: 0.5)

        #expect(reports.map(\.0) == [2])
        #expect(reports.map(\.1) == [4])
        #expect(reports.map(\.2) == [10])
    }

    @Test
    func jumpReportsLanding() async {
        let engine = engine([1, 2, 3])
        await engine.open(1, progress: 0.8)
        var reports: [(ReaderChapter.ID, Int)] = []
        events.onPageChanged = { chapter, page, _ in reports.append((chapter.id, page)) }

        await engine.jump(to: 3)

        #expect(reports.map(\.0) == [3])
        #expect(reports.map(\.1) == [0])
    }

    @Test
    func openMissingReportsNothing() async {
        let engine = engine([1, 2])
        var reports = 0
        events.onPageChanged = { _, _, _ in reports += 1 }

        await engine.open(9, progress: nil)

        #expect(reports == 0)
    }

    @Test
    func edgesFirst() async {
        let engine = engine([1, 2, 3])

        await engine.open(1, progress: nil)

        #expect(!engine.canGoPrevious)
        #expect(engine.canGoNext)
    }

    @Test
    func edgesLast() async {
        let engine = engine([1, 2, 3])

        await engine.open(3, progress: nil)

        #expect(engine.canGoPrevious)
        #expect(!engine.canGoNext)
    }

    @Test
    func edgesClosed() {
        let engine = engine([1, 2])

        #expect(!engine.canGoPrevious)
        #expect(!engine.canGoNext)
    }

    @Test
    func nextChapter() async {
        let engine = engine([1, 2, 3])
        await engine.open(2, progress: 0.8)
        var changes: [(ReaderChapter.ID, Bool)] = []
        events.onChapterChanged = { chapter, explicit in changes.append((chapter.id, explicit)) }

        await engine.nextChapter()

        #expect(engine.current?.id == 3)
        #expect(engine.page == 0)
        #expect(changes.map(\.0) == [3])
        #expect(changes.map(\.1) == [true])
    }

    @Test
    func previousChapter() async {
        let engine = engine([1, 2, 3])
        await engine.open(2, progress: nil)

        await engine.previousChapter()

        #expect(engine.current?.id == 1)
    }

    @Test
    func nextAtEnd() async {
        let engine = engine([1, 2])
        await engine.open(2, progress: nil)
        var changed = false
        events.onChapterChanged = { _, _ in changed = true }

        await engine.nextChapter()

        #expect(engine.current?.id == 2)
        #expect(!changed)
    }

    @Test
    func jumpSame() async {
        let engine = engine([1, 2])
        await engine.open(1, progress: nil)
        var changed = false
        events.onChapterChanged = { _, _ in changed = true }

        await engine.jump(to: 1)

        #expect(!changed)
    }

    @Test(arguments: [(2, 2), (-3, 0), (99, 4)])
    func goToPage(requested: Int, expected: Int) async {
        let engine = engine([1], pages: 5)
        await engine.open(1, progress: nil)

        engine.goToPage(requested)

        #expect(engine.page == expected)
    }

    @Test
    func retryOpenResumes() async {
        let engine = ReaderEngine(
            chapters: [1, 2].map { ReaderChapter(id: $0, number: Double($0), title: "") },
            source: FakePages(count: 10, failing: [2: 1]),
            configuration: ReaderConfiguration())
        await engine.open(2, progress: 0.5)
        let failed = engine.error

        await engine.retry()

        #expect(failed?.isRetryable == true)
        #expect(engine.error == nil)
        #expect(engine.current?.id == 2)
        #expect(engine.page == 4)
    }

    @Test
    func retryJumpJumps() async {
        let engine = ReaderEngine(
            chapters: [1, 2, 3].map { ReaderChapter(id: $0, number: Double($0), title: "") },
            source: FakePages(count: 5, failing: [3: 1]),
            configuration: ReaderConfiguration())
        await engine.open(1, progress: 0.8)
        await engine.jump(to: 3)
        var changes: [(ReaderChapter.ID, Bool)] = []
        engine.host = events
        events.onChapterChanged = { chapter, explicit in changes.append((chapter.id, explicit)) }

        await engine.retry()

        #expect(engine.error == nil)
        #expect(engine.current?.id == 3)
        #expect(engine.page == 0)
        #expect(changes.map(\.0) == [3])
        #expect(changes.map(\.1) == [true])
    }

    @Test
    func retryWithoutFailure() async {
        let source = FakePages()
        let engine = ReaderEngine(
            chapters: [ReaderChapter(id: 1, number: 1, title: "")],
            source: source,
            configuration: ReaderConfiguration())
        await engine.open(1, progress: nil)

        await engine.retry()

        #expect(await source.calls == [1])
    }

    @Test
    func closedIgnoresOpen() async {
        let engine = engine([1])
        engine.close()

        await engine.open(1, progress: nil)

        #expect(engine.current == nil)
    }

    @Test
    func canvasPreloadsAndTrims() async {
        let engine = engine([1, 2, 3, 4])
        let canvas = FakeCanvas()
        engine.attach(canvas: canvas)

        await engine.open(2, progress: nil)
        await engine.drainPreloads()

        #expect(canvas.applied.first == 2)
        #expect(Set(canvas.applied) == [1, 2, 3])
        #expect(canvas.scrolled == ["2:0"])

        let page = ReaderPage(chapter: 3, index: 0, url: Seed.url)
        engine.visiblePageChanged(page, index: 0, total: 5, origin: .reading)
        engine.needsChapter(at: .end)
        await engine.drainPreloads()

        #expect(engine.current?.id == 3)
        #expect(canvas.applied.last == 4)
        #expect(canvas.removed == [1])
        #expect(canvas.pageCount(for: 1) == 0)
        #expect(canvas.pageCount(for: 4) == 5)
    }
}
