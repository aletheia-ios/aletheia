//
//  ChapterOrder.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation

struct ChapterOrder {
    let chapters: [ReaderChapter]
    private let slots: [ReaderChapter.ID: Int]

    init(_ chapters: [ReaderChapter]) {
        self.chapters = chapters
        slots = Self.slots(of: chapters.map(\.id))
    }

    var ids: [ReaderChapter.ID] { chapters.map(\.id) }

    func chapter(_ id: ReaderChapter.ID) -> ReaderChapter? {
        slots[id].map { chapters[$0] }
    }

    func neighbour(of id: ReaderChapter.ID, _ direction: ReadingDirection) -> ReaderChapter? {
        guard let slot = slots[id] else { return nil }
        let next = direction == .forward ? slot + 1 : slot - 1
        return chapters.indices.contains(next) ? chapters[next] : nil
    }

    static func slots<Key: Hashable>(of keys: [Key]) -> [Key: Int] {
        Dictionary(
            keys.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    static func clamp(_ index: Int, count: Int) -> Int {
        min(max(0, index), max(0, count - 1))
    }
}
