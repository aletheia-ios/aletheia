//
//  NeighbourPreloaderTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import Foundation
import Testing

@testable import Aletheia

@MainActor
@Suite("NeighbourPreloader", .timeLimit(.minutes(1)))
struct NeighbourPreloaderTests {
    private let chapters = (1...3).map { ReaderChapter(id: $0, number: Double($0), title: "") }
    private let canvas = FakeCanvas()
    private let runner = NavigationRunner()
    private let source = FakePages(count: 4)
    private let preloader: NeighbourPreloader

    init() {
        preloader = Self.preloader(
            source: source, chapters: chapters, runner: runner, canvas: canvas)
    }

    private static func preloader(
        source: FakePages, chapters: [ReaderChapter], runner: NavigationRunner, canvas: FakeCanvas
    ) -> NeighbourPreloader {
        let window = ChapterWindow(source: source, order: chapters.map(\.id), limit: 3)
        let preloader = NeighbourPreloader(
            window: window, order: ChapterOrder(chapters), runner: runner)
        preloader.canvas = canvas
        return preloader
    }

    @Test
    func requestEndLandsNextChapter() async {
        preloader.request(.end, from: chapters[0])
        await preloader.drain()

        #expect(canvas.applied == [2])
        #expect(canvas.pageCount(for: 2) == 4)
        #expect(preloader.residency.contains(2))
    }

    @Test
    func requestStartLandsPreviousChapter() async {
        preloader.request(.start, from: chapters[1])
        await preloader.drain()

        #expect(canvas.applied == [1])
        #expect(preloader.residency.contains(1))
    }

    @Test
    func requestPastSeriesEdgeDoesNothing() async {
        preloader.request(.start, from: chapters[0])
        preloader.request(.end, from: chapters[2])
        preloader.request(.end, from: nil)
        await preloader.drain()

        #expect(canvas.applied.isEmpty)
        #expect(await source.calls.isEmpty)
    }

    @Test
    func repeatedRequestsLoadOnce() async {
        preloader.request(.end, from: chapters[0])
        preloader.request(.end, from: chapters[0])
        await preloader.drain()

        #expect(await source.calls == [2])
        #expect(canvas.applied == [2])
    }

    @Test
    func admittedChapterIsNotLoaded() async {
        preloader.admit(2)

        preloader.request(.end, from: chapters[0])
        await preloader.drain()

        #expect(await source.calls.isEmpty)
        #expect(canvas.applied.isEmpty)
    }

    @Test
    func evictedChapterLoadsAgain() async {
        preloader.admit(2)
        preloader.evict(2)

        preloader.request(.end, from: chapters[0])
        await preloader.drain()

        #expect(canvas.applied == [2])
    }

    @Test
    func resetForgetsEveryChapter() async {
        preloader.admit(1)
        preloader.admit(2)

        preloader.reset()

        #expect(!preloader.residency.contains(1))
        #expect(!preloader.residency.contains(2))
    }

    @Test
    func closedRunnerBlocksRequests() async {
        runner.close()

        preloader.request(.end, from: chapters[0])
        await preloader.drain()

        #expect(await source.calls.isEmpty)
    }

    @Test
    func landEvictsTheDisplacedChapter() async {
        preloader.admit(1)
        let load = ChapterWindow.Load(
            pages: [ReaderPage(chapter: 3, index: 0, url: Seed.url)], evicted: 1)

        await preloader.land(load, for: 3)

        #expect(canvas.removed == [1])
        #expect(canvas.applied == [3])
        #expect(preloader.residency.contains(3))
        #expect(!preloader.residency.contains(1))
    }

    @Test
    func failureIsRecordedThenRetryNextClearsAndLoads() async {
        let flaky = preloaderFailing(chapter: 2)

        flaky.preloader.request(.end, from: chapters[0])
        await flaky.preloader.drain()
        let failure = flaky.preloader.residency.failure(of: 2)
        let residentAfterFailure = flaky.preloader.residency.contains(2)

        flaky.preloader.retryNext(after: 1, from: chapters[0])
        let clearedAtOnce = flaky.preloader.residency.failure(of: 2) == nil
        await flaky.preloader.drain()

        #expect(failure?.isRetryable == true)
        #expect(!residentAfterFailure)
        #expect(clearedAtOnce)
        #expect(flaky.preloader.residency.contains(2))
        #expect(flaky.canvas.applied == [2])
    }

    private func preloaderFailing(chapter: ReaderChapter.ID) -> (
        preloader: NeighbourPreloader, canvas: FakeCanvas
    ) {
        let canvas = FakeCanvas()
        let source = FakePages(count: 4, failing: [chapter: 1])
        return (
            Self.preloader(
                source: source, chapters: chapters, runner: NavigationRunner(), canvas: canvas),
            canvas
        )
    }
}

@Suite("ChapterResidency")
struct ChapterResidencyTests {
    @Test
    func landingClearsFailure() {
        var residency = ChapterResidency()
        residency.fail(2, URLError(.timedOut))

        residency.land(2)

        #expect(residency.contains(2))
        #expect(residency.failure(of: 2) == nil)
    }

    @Test
    func failureStaysUntilCleared() {
        var residency = ChapterResidency()
        residency.fail(2, URLError(.timedOut))
        let failed = residency.failure(of: 2)

        residency.clearFailure(2)

        #expect(failed?.isRetryable == true)
        #expect(residency.failure(of: 2) == nil)
        #expect(!residency.contains(2))
    }
}
