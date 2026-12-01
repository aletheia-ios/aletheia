//
//  ReaderContent.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import UIKit

struct ReaderContent {
    private var order: [ReaderChapter.ID] = []
    private var slots: [ReaderChapter.ID: Int] = [:]
    private var loaded: [ReaderChapter.ID] = []
    private var pages: [ReaderChapter.ID: [ReaderPage]] = [:]

    private(set) var flat: [ReaderItem] = []
    private var flatPositions: [ReaderItem: Int] = [:]
    private(set) var residentPages: [ReaderPage] = []
    private var residentPositions: [ReaderPage: Int] = [:]
    private var chapterPositions: [ReaderPage: Int] = [:]
    private(set) var revision = 0

    mutating func setOrder(_ value: [ReaderChapter.ID]) {
        order = value
        slots = ChapterOrder.slots(of: value)
        rebuildIndex()
    }

    func accepts(_ chapterPages: [ReaderPage], for chapter: ReaderChapter.ID) -> Bool {
        !chapterPages.isEmpty && slots[chapter] != nil && !loaded.contains(chapter)
    }

    mutating func apply(_ chapterPages: [ReaderPage], for chapter: ReaderChapter.ID) {
        pages[chapter] = chapterPages
        loaded.append(chapter)
        loaded.sort { (slots[$0] ?? 0) < (slots[$1] ?? 0) }
        rebuildIndex()
    }

    mutating func remove(_ chapter: ReaderChapter.ID) -> [ReaderPage] {
        let removed = pages[chapter] ?? []
        pages[chapter] = nil
        loaded.removeAll { $0 == chapter }
        rebuildIndex()
        return removed
    }

    mutating func clear() {
        pages.removeAll()
        loaded.removeAll()
        rebuildIndex()
    }

    func contains(_ chapter: ReaderChapter.ID) -> Bool {
        pages[chapter] != nil
    }

    func pages(in chapter: ReaderChapter.ID) -> [ReaderPage]? {
        pages[chapter]
    }

    func pageCount(for chapter: ReaderChapter.ID) -> Int {
        pages[chapter]?.count ?? 0
    }

    func position(of item: ReaderItem) -> Int? {
        flatPositions[item]
    }

    func index(of page: ReaderPage) -> Int? {
        chapterPositions[page]
    }

    func residentBand(of visible: [ReaderPage], fallback: ReaderPage?) -> Range<Int>? {
        var positions = visible.compactMap { residentPositions[$0] }

        if positions.isEmpty, let fallback, let index = residentPositions[fallback] {
            positions = [index]
        }

        guard let lower = positions.min(), let upper = positions.max() else { return nil }
        return lower..<(upper + 1)
    }

    var snapshot: ReaderController.Snapshot {
        var snapshot = ReaderController.Snapshot()
        snapshot.appendSections(loaded)
        for chapter in loaded {
            snapshot.appendItems(items(for: chapter), toSection: chapter)
        }
        return snapshot
    }

    func items(inSection index: Int) -> [ReaderItem]? {
        guard index < loaded.count else { return nil }
        return items(for: loaded[index])
    }

    func items(for chapter: ReaderChapter.ID) -> [ReaderItem] {
        var items: [ReaderItem] = []

        if chapter == loaded.first, chapter == order.first {
            items.append(.separator(.start))
        }

        items.append(contentsOf: (pages[chapter] ?? []).map(ReaderItem.page))
        items.append(.separator(.after(chapter)))
        return items
    }

    func travelDirection(to boundary: ReaderBoundary, from page: ReaderPage?) -> ReadingDirection {
        guard let page,
            let origin = readingPosition(of: .page(page)),
            let target = readingPosition(of: .separator(boundary))
        else { return .forward }
        return target < origin ? .backward : .forward
    }

    // MARK: Private

    private struct ReadingPosition: Comparable {
        let slot: Int
        let index: Int

        static func < (lhs: Self, rhs: Self) -> Bool {
            lhs.slot == rhs.slot ? lhs.index < rhs.index : lhs.slot < rhs.slot
        }
    }

    private func readingPosition(of item: ReaderItem) -> ReadingPosition? {
        switch item {
        case .page(let page):
            return slots[page.chapter]
                .map { ReadingPosition(slot: $0, index: page.index) }
        case .separator(.start):
            return ReadingPosition(slot: -1, index: .max)
        case .separator(.after(let chapter)):
            return slots[chapter]
                .map { ReadingPosition(slot: $0, index: .max) }
        }
    }

    private mutating func rebuildIndex() {
        flat = loaded.flatMap { items(for: $0) }
        flatPositions = ChapterOrder.slots(of: flat)

        residentPages = loaded.flatMap { pages[$0] ?? [] }
        residentPositions = ChapterOrder.slots(of: residentPages)

        chapterPositions = [:]
        for chapter in loaded {
            for (index, page) in (pages[chapter] ?? []).enumerated() {
                chapterPositions[page] = chapterPositions[page] ?? index
            }
        }

        revision += 1
    }
}
