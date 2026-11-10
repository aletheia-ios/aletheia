//
//  ScreenMapReader.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension ScreenMapCase {
    func openReader(_ mode: ScreenMapMode = .populated, hold: [String] = [], fault: [String] = []) {
        launch(mode, hold: hold, fault: fault)
        tap(app.tab("Home"))
        expect(app.kunonCard)
        app.homeContent.swipeUp()
        app.homeContent.swipeUp()

        for _ in 0..<4 where !app.windows.firstMatch.frame.contains(app.kunonCard.frame) {
            app.onScreen(app.buttons.matching(NSPredicate(format: "label CONTAINS ', Added '"))).swipeLeft()
        }

        tap(app.kunonCard)
        tap(app.detailsContinue)
    }

    func showChrome() {
        guard !app.readerSettings.isHittable else { return }
        app.readerCenter.tap()
        expect(app.readerSettings)
    }

    func openSheet(_ label: String, titled title: String, as id: String) {
        showChrome()
        tap(app.readerAction(label))
        capture(id, settledOn: app.navigationBars[title])
    }
}

final class ScreenMapReader: ScreenMapCase {
    func testOverlay() {
        openReader()
        expect(app.readerPosition)
        showChrome()
        capture("reader.main.overlay-shown", settledOn: app.readerPosition)

        app.readerCenter.tap()
        expectAbsent(app.readerSettings)
        capture("reader.main.overlay-hidden", settledOn: app.windows.firstMatch)
    }

    func testChapterError() {
        launch(.offline)
        tap(app.tab("Home"))
        tap(app.heroStart)
        capture("reader.main.chapter-error", settledOn: app.buttons["Go Back"])
    }

    func testModeMenu() {
        openReader()
        expect(app.readerPosition)
        showChrome()
        tap(app.readerAction("Reading Mode"))
        capture("reader.mode-menu.shown", settledOn: app.menuItem("Vertical"))
    }

    func testReloadConfirm() {
        openReader()
        expect(app.readerPosition)
        showChrome()
        tap(app.readerAction("Reload Chapter"))
        capture("reader.reload-confirm.shown", settledOn: app.alerts["Reload Chapter?"])
        tap(app.alerts.buttons["Cancel"])
    }

    func testPageMenu() {
        openReader()
        expect(app.readerPosition)
        app.readerCenter.press(forDuration: 1)
        capture("reader.page.context-menu", settledOn: app.menuItem("Save to Panels"))
    }

    func testPanelSave() {
        openReader()
        expect(app.readerPosition)
        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Save to Panels"))
        capture("reader.main.panel-saved-banner", settledOn: app.text("Saved to Panels"))

        tap(app.text("Saved to Panels"))
        capture("reader.panel-note.shown", settledOn: app.alerts["Add a Note"])
        tap(app.alerts.buttons["Cancel"])
    }
}

final class ScreenMapReaderSheets: ScreenMapCase {
    func testSettings() {
        openReader()
        openSheet("Reader Settings", titled: "Settings", as: "reader.settings.populated")
    }

    func testFilters() {
        openReader()
        openSheet("Page Filters", titled: "Filters", as: "reader.filters.populated")
    }

    func testTapZones() {
        openReader()
        openSheet("Tap Zones", titled: "Tap Zones", as: "reader.tap-zones.populated")
    }

    func testSources() {
        openReader()
        openSheet("Switch Source", titled: "Read From", as: "reader.sources.populated")
    }

    func testComments() {
        openReader()
        showChrome()
        tap(app.readerAction("Comments"))
        capture("reader.comments.unsupported", settledOn: app.text("Comments Unavailable"))
    }

    func testInfo() {
        openReader()
        showChrome()
        tap(app.readerAction("Series info"))
        capture("reader.info.populated", settledOn: app.sheetClose)
    }

    func testChapters() {
        openReader()
        expect(app.readerPosition)
        showChrome()
        tap(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chapter '")).firstMatch)
        capture("reader.chapters.populated", settledOn: app.navigationBars.firstMatch)
    }
}

final class ScreenMapReaderMore: ScreenMapCase {
    func testAutoScroll() {
        openReader()
        expect(app.readerPosition)
        showChrome()
        tap(app.readerAction("Auto Scroll"))
        capture("reader.main.auto-scrolling", settledOn: app.readerAction("Pause Auto Scroll"))
    }

    func testTranslationTerms() {
        openReader()
        expect(app.readerPosition)
        showChrome()
        tap(app.readerAction("Translate"))
        capture("reader.translation-terms.shown", settledOn: app.text("Before You Translate"))
    }

    func testPhotosPrompt() {
        openReader()
        expect(app.readerPosition)
        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Save"))

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        capture("reader.photos-permission.system-prompt", settledOn: springboard.alerts.firstMatch)

        tap(springboard.alerts.buttons["Don\u{2019}t Allow"])
        capture("reader.save-result.failed", settledOn: app.alerts.firstMatch)
    }

    func testChapterEnd() {
        openReader()
        expect(app.readerPosition)
        showChrome()
        app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 1)
        expect(app.text("25 / 25"))
        app.readerCenter.tap()
        expectAbsent(app.readerSettings)

        let swipes: [() -> Void] = [{ self.app.swipeLeft() }, { self.app.swipeUp() }, { self.app.swipeRight() }]

        for swipe in swipes where !app.text("Finished").waitForExistence(timeout: 5) {
            swipe()
        }

        let id = app.text("You're all caught up").exists
            ? "reader.separator.caught-up"
            : app.buttons["Try Again"].exists ? "reader.separator.failed" : "reader.separator.up-next"
        capture(id, settledOn: app.text("Finished"))
    }
}
