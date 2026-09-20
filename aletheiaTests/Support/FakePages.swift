//
//  FakePages.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
@testable import aletheia

actor FakePages: ReaderPageSource {
    private(set) var calls: [ReaderChapter.ID] = []
    private let count: Int
    private let empty: Set<ReaderChapter.ID>

    init(count: Int = 3, empty: Set<ReaderChapter.ID> = []) {
        self.count = count
        self.empty = empty
    }

    func pages(for chapter: ReaderChapter.ID) async throws -> [ReaderPage] {
        calls.append(chapter)
        guard !empty.contains(chapter) else { return [] }
        return (0..<count).map { index in
            ReaderPage(chapter: chapter, index: index, url: Seed.url.appending(path: "\(chapter)/\(index)"))
        }
    }
}
