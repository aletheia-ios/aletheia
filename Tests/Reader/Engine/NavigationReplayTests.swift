//
//  NavigationReplayTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import Foundation
import Testing

@testable import Aletheia

private actor ScriptedPages: ReaderPageSource {
    private(set) var calls: [ReaderChapter.ID] = []
    private var failures: [Int]

    init(failingCalls: [Int]) {
        failures = failingCalls
    }

    func pages(for chapter: ReaderChapter.ID) async throws -> [ReaderPage] {
        calls.append(chapter)
        if failures.contains(calls.count) { throw URLError(.timedOut) }
        return (0..<10).map {
            ReaderPage(
                chapter: chapter, index: $0, url: Seed.url.appending(path: "\(chapter)/\($0)"))
        }
    }
}

@MainActor
@Suite("NavigationRunner.replay", .timeLimit(.minutes(1)))
struct NavigationReplayTests {
    private func engine(failingCalls: [Int], canvas: FakeCanvas? = nil) -> (
        ReaderEngine, ScriptedPages
    ) {
        let source = ScriptedPages(failingCalls: failingCalls)
        let engine = ReaderEngine(
            chapters: [ReaderChapter(id: 1, number: 1, title: "")],
            source: source,
            configuration: ReaderConfiguration())
        if let canvas { engine.attach(canvas: canvas) }
        return (engine, source)
    }

    @Test
    func retryReplaysFailedOpenAtPage() async {
        let (engine, source) = engine(failingCalls: [1])
        await engine.open(1, progress: 0.9, page: 3)
        let failed = engine.error

        await engine.retry()

        #expect(failed?.isRetryable == true)
        #expect(engine.error == nil)
        #expect(engine.page == 3)
        #expect(await source.calls == [1, 1])
    }

    @Test
    func retryReplaysFailedReloadAtPage() async {
        let (engine, source) = engine(failingCalls: [2])
        await engine.open(1, progress: nil)
        engine.goToPage(6)
        await engine.reload(1)
        let failed = engine.error

        await engine.retry()

        #expect(failed?.isRetryable == true)
        #expect(engine.error == nil)
        #expect(engine.current?.id == 1)
        #expect(engine.page == 6)
        #expect(await source.calls == [1, 1, 1])
    }

    @Test
    func retryReplaysReloadEvictingOnlyThatChapter() async {
        let canvas = FakeCanvas()
        let (engine, _) = engine(failingCalls: [2], canvas: canvas)
        await engine.open(1, progress: nil)
        await engine.reload(1)

        await engine.retry()

        #expect(canvas.removed == [1, 1])
        #expect(canvas.pageCount(for: 1) == 10)
        #expect(canvas.bypassed.isEmpty)
    }

    @Test
    func retryReplaysReloadDiscardingNeighbours() async {
        let canvas = FakeCanvas()
        let (engine, _) = engine(failingCalls: [2], canvas: canvas)
        await engine.open(1, progress: nil)
        await engine.reload(1, discardingNeighbours: true)

        await engine.retry()

        #expect(canvas.removed.isEmpty)
        #expect(engine.error == nil)
        #expect(canvas.pageCount(for: 1) == 10)
        #expect(canvas.bypassed.isEmpty)
    }

    @Test
    func retryReplaysReloadBypassingCache() async {
        let canvas = FakeCanvas()
        let (engine, _) = engine(failingCalls: [2], canvas: canvas)
        await engine.open(1, progress: nil)
        await engine.reload(1, discardingNeighbours: true, bypassingCache: true)
        let failedBypass = canvas.bypassed

        await engine.retry()

        #expect(failedBypass.isEmpty)
        #expect(engine.error == nil)
        #expect(canvas.bypassed.map(\.chapter) == Array(repeating: 1, count: 10))
    }

    @Test
    func retryClearsFailureOnce() async {
        let (engine, source) = engine(failingCalls: [1])
        await engine.open(1, progress: nil)

        await engine.retry()
        await engine.retry()

        #expect(await source.calls == [1, 1])
    }
}
