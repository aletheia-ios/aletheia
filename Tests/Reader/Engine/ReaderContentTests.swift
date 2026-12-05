//
//  ReaderContentTests.swift
//  Tests
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation
import Testing

@testable import Aletheia

@MainActor
@Suite("ReaderContent")
struct ReaderContentTests {
    private func pages(_ chapter: ReaderChapter.ID, count: Int = 2) -> [ReaderPage] {
        (0..<count).map {
            ReaderPage(
                chapter: chapter, index: $0, url: Seed.url.appending(path: "\(chapter)/\($0)"))
        }
    }

    @Test
    func startSeparatorOnlyForFirstInOrder() {
        var content = ReaderContent()
        content.setOrder([1, 2, 3])

        content.apply(pages(2), for: 2)
        let before = content.flat.first
        content.apply(pages(1), for: 1)

        #expect(before == .page(pages(2)[0]))
        #expect(content.flat.first == .separator(.start))
        #expect(content.items(for: 2).first == .page(pages(2)[0]))
    }

    @Test
    func removeRebuildsIndex() {
        var content = ReaderContent()
        content.setOrder([1, 2, 3])
        content.apply(pages(1), for: 1)
        content.apply(pages(2), for: 2)

        let removed = content.remove(1)

        #expect(removed == pages(1))
        #expect(content.flat == [.page(pages(2)[0]), .page(pages(2)[1]), .separator(.after(2))])
        #expect(content.position(of: .page(pages(2)[0])) == 0)
        #expect(content.index(of: pages(2)[1]) == 1)
        #expect(!content.contains(1))
        #expect(content.pageCount(for: 2) == 2)
    }

    @Test
    func acceptsOnlyNewChaptersInOrder() {
        var content = ReaderContent()
        content.setOrder([1, 2])
        content.apply(pages(1), for: 1)

        #expect(!content.accepts(pages(1), for: 1))
        #expect(!content.accepts(pages(9), for: 9))
        #expect(!content.accepts([], for: 2))
        #expect(content.accepts(pages(2), for: 2))
    }

    @Test
    func travelDirection() {
        var content = ReaderContent()
        content.setOrder([1, 2])
        content.apply(pages(1), for: 1)
        content.apply(pages(2), for: 2)

        #expect(content.travelDirection(to: .after(1), from: pages(2)[0]) == .backward)
        #expect(content.travelDirection(to: .after(1), from: pages(1)[1]) == .forward)
        #expect(content.travelDirection(to: .after(1), from: nil) == .forward)
    }
}
