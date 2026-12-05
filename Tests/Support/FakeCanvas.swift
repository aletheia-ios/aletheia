//
//  FakeCanvas.swift
//  Tests
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation

@testable import Aletheia

@MainActor
final class FakeCanvas: ReaderCanvas {
    private(set) var applied: [ReaderChapter.ID] = []
    private(set) var removed: [ReaderChapter.ID] = []
    private(set) var scrolled: [String] = []
    private(set) var bypassed: [ReaderPage] = []
    private var counts: [ReaderChapter.ID: Int] = [:]

    var visiblePages: Set<ReaderPage> { [] }

    var landing = ReaderImage.Landing()

    func setOrder(_ value: [ReaderChapter.ID]) {}

    func bypassCache(for chapterPages: [ReaderPage]) {
        bypassed.append(contentsOf: chapterPages)
    }

    func apply(_ chapterPages: [ReaderPage], for chapter: ReaderChapter.ID) async {
        applied.append(chapter)
        counts[chapter] = chapterPages.count
    }

    func remove(_ chapter: ReaderChapter.ID) async {
        removed.append(chapter)
        counts[chapter] = nil
    }

    func clear() async {
        counts = [:]
    }

    func scroll(to chapter: ReaderChapter.ID, page index: Int, animated: Bool) {
        scrolled.append("\(chapter):\(index)")
    }

    func advance(by pages: Int) -> Bool { false }

    func update(_ value: ReaderConfiguration) {}

    func startAutoScroll() {}

    func stopAutoScroll() {}

    func resetAutoAdvance() {}

    func reloadSeparators() {}

    private(set) var stoppedLoading = 0
    var onStopLoading: (() -> Void)?

    func stopLoading() {
        stoppedLoading += 1
        onStopLoading?()
    }

    func pageCount(for chapter: ReaderChapter.ID) -> Int {
        counts[chapter] ?? 0
    }
}
