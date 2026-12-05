//
//  NeighbourPreloader.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation

@MainActor
final class NeighbourPreloader {
    private struct Preload {
        let token: Int
        let task: Task<Void, Never>
    }

    weak var canvas: (any ReaderCanvas)?
    private(set) var residency = ChapterResidency()

    private let window: ChapterWindow
    private let order: ChapterOrder
    private let runner: NavigationRunner

    private var preloads: [ReaderChapter.ID: Preload] = [:]
    private var tokens = 0

    init(window: ChapterWindow, order: ChapterOrder, runner: NavigationRunner) {
        self.window = window
        self.order = order
        self.runner = runner
    }

    func cancel() {
        for preload in preloads.values {
            preload.task.cancel()
        }
        preloads.removeAll()
    }

    func admit(_ chapter: ReaderChapter.ID) {
        residency.insert(chapter)
    }

    func evict(_ chapter: ReaderChapter.ID) {
        residency.remove(chapter)
    }

    func reset() {
        residency.removeAll()
    }

    func drain() async {
        while let pending = preloads.values.first {
            await pending.task.value
        }
    }

    func land(_ load: ChapterWindow.Load, for chapter: ReaderChapter.ID) async {
        await canvas?.apply(load.pages, for: chapter)
        residency.land(chapter)

        if let evicted = load.evicted {
            await canvas?.remove(evicted)
            residency.remove(evicted)
        }
    }

    func retryNext(after id: ReaderChapter.ID, from current: ReaderChapter?) {
        guard let next = order.neighbour(of: id, .forward) else { return }

        residency.clearFailure(next.id)
        canvas?.reloadSeparators()
        request(.end, from: current)
    }

    func request(_ position: ReaderController.Position, from current: ReaderChapter?) {
        guard !runner.closed, !runner.navigating else { return }
        guard let current,
            let target = order.neighbour(of: current.id, position == .end ? .forward : .backward),
            preloads[target.id] == nil, !residency.contains(target.id)
        else { return }

        let mine = runner.generation
        tokens += 1
        let token = tokens

        let task = Task { @MainActor [self] in
            defer {
                if preloads[target.id]?.token == token { preloads[target.id] = nil }
            }

            do {
                let load = try await window.load(target.id)
                try await runner.present { [self] in
                    try runner.proceed(mine)
                    guard !residency.contains(target.id) else { return }

                    await land(load, for: target.id)
                    canvas?.reloadSeparators()
                }
            } catch {
                guard !runner.closed, runner.generation == mine, !Failure.isCancellation(error)
                else { return }
                residency.fail(target.id, error)
                canvas?.reloadSeparators()
            }
        }
        preloads[target.id] = Preload(token: token, task: task)
    }
}
