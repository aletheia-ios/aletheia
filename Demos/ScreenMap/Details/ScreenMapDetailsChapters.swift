//
//  ScreenMapDetailsChapters.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapDetailsChapters: ScreenMapCase {
    private func openChapters() {
        launch(.populated)
        openFirstSeries()
        reveal(app.sortChapters)
    }

    func testHeaderMenus() {
        openChapters()

        tap(app.sortChapters)
        capture("details.chapters.sort-menu", settledOn: app.menuItem("Latest Chapter"))
        dismissMenu()

        tap(app.chapterPriority)
        capture("details.chapters.priority-menu", settledOn: app.menuItem("Show Duplicates"))
    }

    func testCadenceBanner() {
        openChapters()
        capture(
            "details.chapters.next-banner",
            settledOn: app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chapters arrive'")).firstMatch)
    }

    func testFilters() {
        openChapters()

        tap(app.chapterFilters)
        capture("details.chapters.filters", settledOn: app.navigationBars["Filters"])
    }

    func testExpanded() {
        openChapters()

        let showAll = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show All'")).firstMatch
        tapRevealed(showAll)
        expectAbsent(showAll)
        capture("details.chapters.expanded", settledOn: app.anyChapterRow)
    }

    func testRowMenu() {
        openChapters()

        let row = app.anyChapterRow
        reveal(row)
        row.press(forDuration: 1)
        capture("details.chapters.row-menu", settledOn: app.menuItem("Copy Link"))
    }

    private func peek(_ row: XCUIElement, by dx: CGFloat) {
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)))
    }

    private func button(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != 'arrow.down.circle'", label))
            .firstMatch
    }

    func testSwipes() {
        openChapters()

        let row = app.anyChapterRow
        reveal(row)
        peek(row, by: 110)
        capture("details.chapters.swipe-leading", settledOn: button("Mark as Read"))
    }

    func testSwipeTrailing() {
        openChapters()

        let row = app.anyChapterRow
        reveal(row)
        peek(row, by: -140)
        capture("details.chapters.swipe-trailing-download", settledOn: button("Download"))
    }

    private var secondChapterRow: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chapter ' AND label CONTAINS ', •,'"))
            .element(boundBy: 1)
    }

    func testFailedDownload() {
        openChapters()

        let row = secondChapterRow
        reveal(row)
        tap(app.buttons.matching(NSPredicate(format: "label == 'Download'")).element(boundBy: 1))
        expect(app.buttons["Download failed, tap to retry"].firstMatch)
        peek(row, by: -160)
        capture("details.chapters.swipe-trailing-failed", settledOn: button("Retry"))
    }

    func testRowFailedOffline() {
        launch(.offline)
        openFirstSeries()

        let row = app.anyChapterRow
        reveal(row)
        tap(app.buttons["Download"].firstMatch)
        capture(
            "details.chapters.row-failed",
            settledOn: app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'failed'")).firstMatch)
    }

    func testPrioritySheets() {
        openChapters()

        tap(app.chapterPriority)
        tap(app.menuButton("Scanlators"))
        capture("details.sources.scanlator-order", settledOn: app.navigationBars["Scanlator Priority"])
        tap(app.buttons["Cancel"].firstMatch)
        expectAbsent(app.navigationBars["Scanlator Priority"])

        tap(app.chapterPriority)
        tap(app.menuButton("Languages"))
        capture("details.sources.language-order", settledOn: app.navigationBars["Language Priority"])
    }
}
