//
//  NavigationRunner.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation

@MainActor
final class NavigationRunner {
    enum Request {
        case open(ReaderChapter.ID, progress: Double?, page: Int?)
        case jump(ReaderChapter.ID)
        case reload(ReaderChapter.ID, discardingNeighbours: Bool)

        var chapter: ReaderChapter.ID {
            switch self {
            case .open(let id, _, _), .jump(let id), .reload(let id, _): id
            }
        }
    }

    weak var engine: ReaderEngine?

    private(set) var navigating = false
    private(set) var generation = 0
    private(set) var destination: ReaderChapter.ID?
    private(set) var closed = false

    private var navigation: Task<Void, Never>?
    private var presenting: Task<Void, Error>?
    private var failed: Request?

    var hasFailed: Bool { failed != nil }

    func close() {
        closed = true
        generation += 1
        navigation?.cancel()
        navigation = nil
    }

    func proceed(_ mine: Int) throws {
        guard !closed, generation == mine else { throw CancellationError() }
    }

    func navigate(
        _ request: Request,
        _ body: @escaping @MainActor (Int) async throws -> Void
    ) async {
        guard !closed else { return }

        let chapter = request.chapter
        generation += 1
        let mine = generation
        navigation?.cancel()

        destination = chapter
        navigating = true
        engine?.navigationBegan()

        let task = Task { @MainActor [self] in
            do {
                try await body(mine)
                if generation == mine {
                    engine?.navigationSucceeded()
                    failed = nil
                }
            } catch {
                if !closed, generation == mine, !Failure.isCancellation(error) {
                    engine?.navigationFailed(
                        ChapterResidency.failure(error, loading: chapter, as: "load"))
                    failed = request
                }
            }

            guard !closed, generation == mine else { return }
            navigating = false
            destination = nil
            engine?.navigationEnded(failed: failed != nil)
        }
        navigation = task
        await task.value
    }

    func present(_ body: @escaping @MainActor () async throws -> Void) async throws {
        let previous = presenting
        let task = Task { @MainActor in
            _ = await previous?.result
            try await body()
        }
        presenting = task
        try await task.value
    }

    func retry() async {
        guard let engine, let request = failed else { return }
        failed = nil

        switch request {
        case .open(let chapter, let progress, let page):
            await engine.open(chapter, progress: progress, page: page)
        case .jump(let chapter):
            await engine.jump(to: chapter)
        case .reload(let chapter, let discardingNeighbours):
            await engine.reload(chapter, discardingNeighbours: discardingNeighbours)
        }
    }
}
