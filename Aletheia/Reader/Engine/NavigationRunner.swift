//
//  NavigationRunner.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation

@MainActor
protocol NavigationHost: AnyObject {
    func navigationBegan()
    func navigationSucceeded()
    func navigationFailed(_ reason: ReaderError)
    func navigationEnded(failed: Bool)
    func replay(_ request: NavigationRunner.Request) async
}

@MainActor
final class NavigationRunner {
    enum Request {
        case open(ReaderChapter.ID, progress: Double?, page: Int?)
        case jump(ReaderChapter.ID)
        case reload(ReaderChapter.ID, discardingNeighbours: Bool, bypassingCache: Bool)

        var chapter: ReaderChapter.ID {
            switch self {
            case .open(let id, _, _), .jump(let id), .reload(let id, _, _): id
            }
        }
    }

    weak var host: (any NavigationHost)?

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
        host?.navigationBegan()

        let task = Task { @MainActor [self] in
            do {
                try await body(mine)
                if generation == mine {
                    host?.navigationSucceeded()
                    failed = nil
                }
            } catch {
                if !closed, generation == mine, !Failure.isCancellation(error) {
                    host?.navigationFailed(.loading(chapter, stage: "load", error: error))
                    failed = request
                }
            }

            guard !closed, generation == mine else { return }
            navigating = false
            destination = nil
            host?.navigationEnded(failed: failed != nil)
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
        guard let host, let request = failed else { return }
        failed = nil
        await host.replay(request)
    }
}
