//
//  FakePages.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation

@testable import Aletheia

actor FakePages: ReaderPageSource {
    private(set) var calls: [ReaderChapter.ID] = []
    private let count: Int
    private let empty: Set<ReaderChapter.ID>
    private var failing: [ReaderChapter.ID: Int]
    private let sizes: [ReaderChapter.ID: CGSize]

    init(
        count: Int = 3,
        empty: Set<ReaderChapter.ID> = [],
        failing: [ReaderChapter.ID: Int] = [:],
        sizes: [ReaderChapter.ID: CGSize] = [:]
    ) {
        self.count = count
        self.empty = empty
        self.failing = failing
        self.sizes = sizes
    }

    func pages(for chapter: ReaderChapter.ID) async throws -> [ReaderPage] {
        calls.append(chapter)
        if let remaining = failing[chapter], remaining > 0 {
            failing[chapter] = remaining - 1
            throw URLError(.timedOut)
        }
        guard !empty.contains(chapter) else { return [] }
        return (0..<count).map { index in
            ReaderPage(
                chapter: chapter, index: index,
                url: Seed.url.appending(path: "\(chapter)/\(index)"), size: sizes[chapter])
        }
    }
}
