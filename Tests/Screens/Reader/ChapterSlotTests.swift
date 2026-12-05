//
//  ChapterSlotTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Tagged
import Testing

@testable import Aletheia

@Suite("ChapterSlot")
struct ChapterSlotTests {

    private func row(
        _ id: Int64, number: Double, progress: Double = 0, path: String? = nil,
        source: String? = "moe.test.a", originId: Int64? = nil
    ) -> ChapterSlot.Row {
        ChapterSlot.Row(
            id: id, originId: originId ?? id, number: number, title: "", scanlator: "Group",
            language: .english, publishedDate: .distantPast, progress: progress, path: path,
            slug: "c\(id)", originSlug: "o\(id)", sourceSlug: source, sourceName: source)
    }

    @Test
    func groups() {
        let rows = [row(1, number: 1), row(2, number: 1), row(3, number: 2), row(4, number: 2.5)]

        let slots = ChapterSlot.group(rows) { _ in nil }

        #expect(slots.map(\.number) == [1, 2, 2.5])
        #expect(slots[0].options.map(\.id.rawValue) == [1, 2])
        #expect(slots[0].chapter == 1)
        #expect(slots[0].hasAlternatives)
        #expect(!slots[1].hasAlternatives)
    }

    @Test
    func empty() {
        let slots = ChapterSlot.group([]) { _ in nil }

        #expect(slots.isEmpty)
    }

    @Test
    func icons() {
        let icon = URL(string: "https://example.test/icon.png")!
        let rows = [row(1, number: 1), row(2, number: 1, source: nil)]

        let slots = ChapterSlot.group(rows) { slug in slug == "moe.test.a" ? icon : nil }

        #expect(slots[0].options.map(\.sourceIcon) == [icon, nil])
    }

    @Test
    func sourceList() {
        var first = row(1, number: 1)
        let list = URL(string: "https://lists.example/index.json")!
        first.sourceList = list
        let rows = [first, row(2, number: 1)]

        let slots = ChapterSlot.group(rows) { _ in nil }

        #expect(slots[0].options.map(\.sourceList) == [list, nil])
    }

    @Test
    func origins() {
        let rows = [row(1, number: 1), row(2, number: 1), row(3, number: 1, originId: 1)]

        let slots = ChapterSlot.group(rows) { _ in nil }

        #expect(slots[0].origins.map(\.id.rawValue) == [1, 2])
    }

    @Test
    func downloaded() {
        let rows = [row(1, number: 1, path: "chapters/1"), row(2, number: 1)]

        let slots = ChapterSlot.group(rows) { _ in nil }

        #expect(slots[0].options.map(\.downloaded) == [true, false])
        #expect(slots[0].options[0].chapterSlug == "c1")
        #expect(slots[0].options[0].seriesSlug == "o1")
    }

    @Test
    func progressMax() {
        let slots = ChapterSlot.group([
            row(1, number: 1, progress: 0.2), row(2, number: 1, progress: 0.7),
        ]) { _ in nil }

        let progress = slots[0].progress

        #expect(progress == 0.7)
        #expect(slots[0].started)
        #expect(!slots[0].finished)
    }

    @Test(arguments: [(0.0, false, false), (0.5, true, false), (1.0, false, true)])
    func state(progress: Double, started: Bool, finished: Bool) {
        let slot = ChapterSlot.group([row(1, number: 1, progress: progress)]) { _ in nil }[0]

        #expect(slot.started == started)
        #expect(slot.finished == finished)
    }
}
