//
//  ChapterWindow.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

actor ChapterWindow {
    private let source: any ReaderPageSource
    private let limit: Int

    private let slots: [ReaderChapter.ID: Int]

    private var pages: [ReaderChapter.ID: [ReaderPage]] = [:]
    private var anchor: ReaderChapter.ID?

    private struct Request {
        let id: Int
        let task: Task<[ReaderPage], Error>
    }

    private var inFlight: [ReaderChapter.ID: Request] = [:]
    private var landed: [ReaderChapter.ID: Int] = [:]
    private var requests = 0

    struct Load: Sendable {
        let pages: [ReaderPage]
        let evicted: ReaderChapter.ID?
    }

    init(source: any ReaderPageSource, order: [ReaderChapter.ID], limit: Int) {
        self.source = source
        self.limit = max(1, limit)
        self.slots = Dictionary(
            uniqueKeysWithValues: order.enumerated().map { ($0.element, $0.offset) }
        )
    }

    func load(_ id: ReaderChapter.ID) async throws -> Load {
        if let cached = pages[id] {
            return Load(pages: cached, evicted: nil)
        }

        let request: Request
        if let running = inFlight[id] {
            request = running
        } else {
            requests += 1
            request = Request(
                id: requests,
                task: Task<[ReaderPage], Error> { [source] in
                    let fetched = try await source.pages(for: id)
                    guard !fetched.isEmpty else { throw ReaderError.noPages(id) }
                    return fetched
                }
            )
            inFlight[id] = request
        }

        let fetched: [ReaderPage]
        do {
            fetched = try await request.task.value
        } catch {
            if inFlight[id]?.id == request.id { inFlight[id] = nil }
            throw error
        }

        if inFlight[id]?.id == request.id {
            inFlight[id] = nil
            pages[id] = fetched
            landed[id] = request.id
            return Load(pages: fetched, evicted: evictIfNeeded(protecting: id))
        }

        if landed[id] == request.id, let stored = pages[id] {
            return Load(pages: stored, evicted: nil)
        }

        throw CancellationError()
    }

    func touch(_ id: ReaderChapter.ID) {
        anchor = id
    }

    func evict(_ id: ReaderChapter.ID) {
        pages[id] = nil
        landed[id] = nil
        inFlight.removeValue(forKey: id)?.task.cancel()
    }

    func clear(keeping keep: ReaderChapter.ID? = nil) {
        let survivor = keep.flatMap { id in pages[id].map { (id, $0, landed[id]) } }
        for load in inFlight.values {
            load.task.cancel()
        }
        inFlight.removeAll()
        pages.removeAll()
        landed.removeAll()

        if let survivor {
            pages[survivor.0] = survivor.1
            landed[survivor.0] = survivor.2
        }
        if let keep { anchor = keep }
    }

    // MARK: Private

    private func evictIfNeeded(protecting keep: ReaderChapter.ID) -> ReaderChapter.ID? {
        guard pages.count > limit else { return nil }

        let origin = slots[anchor ?? keep] ?? 0
        let victim = pages.keys
            .filter { $0 != keep && $0 != anchor }
            .sorted { a, b in
                let da = abs((slots[a] ?? 0) - origin)
                let db = abs((slots[b] ?? 0) - origin)
                return da == db ? (slots[a] ?? 0) < (slots[b] ?? 0) : da > db
            }
            .first

        guard let victim else { return nil }
        evict(victim)
        return victim
    }
}
