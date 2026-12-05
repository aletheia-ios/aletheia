//
//  ChapterOrderTests.swift
//  Tests
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Testing

@testable import Aletheia

@Suite("ChapterOrder")
struct ChapterOrderTests {
    private let order = ChapterOrder(
        [1, 2, 3].map { ReaderChapter(id: $0, number: Double($0), title: "") })

    @Test
    func neighbours() {
        #expect(order.neighbour(of: 2, .forward)?.id == 3)
        #expect(order.neighbour(of: 2, .backward)?.id == 1)
        #expect(order.neighbour(of: 3, .forward) == nil)
        #expect(order.neighbour(of: 1, .backward) == nil)
        #expect(order.neighbour(of: 9, .forward) == nil)
    }

    @Test(arguments: [(-3, 0), (2, 2), (9, 4)])
    func clamps(index: Int, expected: Int) {
        #expect(ChapterOrder.clamp(index, count: 5) == expected)
    }

    @Test
    func emptyClampsToZero() {
        #expect(ChapterOrder.clamp(4, count: 0) == 0)
    }

    @Test
    func duplicateKeepsFirst() {
        let order = ChapterOrder([
            ReaderChapter(id: 1, number: 1, title: "a"),
            ReaderChapter(id: 2, number: 2, title: ""),
            ReaderChapter(id: 1, number: 3, title: "b"),
        ])

        #expect(order.chapter(1)?.title == "a")
        #expect(order.neighbour(of: 1, .forward)?.id == 2)
        #expect(ChapterOrder.slots(of: [7, 8, 7]) == [7: 0, 8: 1])
    }
}
