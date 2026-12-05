//
//  SeparatorBoardTests.swift
//  Tests
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Testing

@testable import Aletheia

@MainActor
@Suite("SeparatorBoard")
struct SeparatorBoardTests {
    private let board = SeparatorBoard(
        order: ChapterOrder([1, 2].map { ReaderChapter(id: $0, number: Double($0), title: "") }),
        boundaries: [:])

    @Test
    func loadingUntilResident() {
        #expect(board.destination(after: 1, residency: ChapterResidency()) == .loading(number: 2))
    }

    @Test
    func chapterOnceResident() {
        var residency = ChapterResidency()
        residency.insert(2)

        #expect(board.destination(after: 1, residency: residency) == .chapter(number: 2, title: ""))
    }

    @Test
    func failedWinsOverResident() {
        var residency = ChapterResidency()
        residency.insert(2)
        residency.fail(2, ReaderError.offline(2))

        #expect(board.destination(after: 1, residency: residency) == .failed(.offline(2)))
    }

    @Test
    func caughtUpAtEnd() {
        #expect(board.destination(after: 2, residency: ChapterResidency()) == .caughtUp)
        #expect(board.destination(after: 9, residency: ChapterResidency()) == .caughtUp)
    }

    @Test
    func crossesOnce() {
        var board = self.board

        let first = board.cross(1)
        let second = board.cross(1)

        #expect(first)
        #expect(!second)
        #expect(
            board.separator(for: .after(1), direction: .forward, residency: ChapterResidency())
                .crossed)
    }
}
