//
//  ScreenMapReaderStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapReaderStaged: ScreenMapCase {
    func testMainLoading() {
        openReader(hold: ["reader"])

        capture("reader.main.loading", settledOn: app.buttons["Close"].firstMatch)
    }

    func testMainFailed() {
        openReader(fault: ["reader"])

        capture("reader.main.failed", settledOn: app.couldnt)
    }

    func testPageLoading() {
        openReader(hold: ["reader-page"])

        expectAbsent(app.tapZoneMark)
        capture("reader.page.loading", settledOn: app.windows.firstMatch)
    }

    func testPageFailed() {
        openReader(fault: ["reader-page"])

        expectAbsent(app.tapZoneMark)
        capture("reader.page.failed", settledOn: app.buttons["Try Again"].firstMatch)
    }

    func testChaptersLoading() {
        openReader(hold: ["reader-chapters"])
        expect(app.readerPosition)

        showChrome()
        tap(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chapter '")).firstMatch)
        capture("reader.chapters.loading", settledOn: app.navigationBars.firstMatch)
    }

    func testSourcesLoading() {
        openReader(hold: ["reader-chapters"])
        expect(app.readerPosition)

        openSheet("Switch Source", titled: "Read From", as: "reader.sources.loading")
    }

    func testInfoLoading() {
        openReader(hold: ["reader-info"])
        expect(app.readerPosition)

        showChrome()
        tap(app.readerAction("Series info"))
        capture("reader.info.loading", settledOn: app.sheetClose)
    }

    func testCommentsLoading() {
        openReader(hold: ["reader-comments"])
        expect(app.readerPosition)

        showChrome()
        tap(app.readerAction("Comments"))
        capture("reader.comments.loading", settledOn: app.sheetClose)
    }

    private func findText() {
        expect(app.readerPosition)

        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Find Text"))
    }

    private var detectorTitle: XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Panel Detector'")).firstMatch
    }

    func testWandDownloading() {
        openReader(hold: ["wand-downloading"])
        findText()

        capture("reader.wand-unavailable.downloading", settledOn: detectorTitle)
    }

    func testWandMissing() {
        openReader(hold: ["wand-missing"])
        findText()

        capture("reader.wand-unavailable.missing", settledOn: detectorTitle)
    }

    func testWandPreparing() {
        openReader(hold: ["wand-preparing"])
        findText()

        capture("reader.wand-unavailable.preparing", settledOn: detectorTitle)
    }

    func testWandUnavailableFailed() {
        openReader(fault: ["wand-unavailable"])
        findText()

        capture("reader.wand-unavailable.failed", settledOn: detectorTitle)
    }

    func testWandFailed() {
        openReader(fault: ["wand-run"])
        findText()

        capture("reader.wand-failed.shown", settledOn: app.alerts["Couldn't Find Bubbles"])
        tap(app.alerts.buttons.firstMatch)
    }

    func testPanelSaveFailed() {
        openReader(fault: ["reader-bookmark"])
        expect(app.readerPosition)

        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Save to Panels"))
        capture("reader.panel-save.failed", settledOn: app.alerts.firstMatch)
        tap(app.alerts.buttons["OK"])
    }

    func testSeparatorLoading() {
        openReader(hold: ["reader-next"])
        openReaderAtEnd()

        app.swipeLeft()
        capture("reader.separator.loading", settledOn: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Loading Chapter'")).firstMatch)
    }
}
