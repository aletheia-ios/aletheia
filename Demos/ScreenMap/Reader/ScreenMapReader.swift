//
//  ScreenMapReader.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension ScreenMapCase {
    func openReader(_ mode: ScreenMapMode = .populated, chapter: Int = 8, hold: [String] = [], fault: [String] = []) {
        launch(mode, hold: hold, fault: fault)

openFirstSeries()
        reveal(app.sortChapters)

        let showAll = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show All'")).firstMatch
        tapRevealed(showAll)
        expectAbsent(showAll)

        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Chapter \(chapter), ")).firstMatch
        reveal(row)
        tap(row)
    }

    func expectSingleMenu(_ label: String) {
        let menu = app.buttons[label].firstMatch
        expect(menu)
        XCTAssertEqual(
            menu.descendants(matching: .button).count, 0,
            "\(label) has a nested button: \(menu.debugDescription)")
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

    func testOverlayAudit() throws {
        openReader()
        expect(app.readerPosition)

        showChrome()
        try app.performAccessibilityAudit(for: .sufficientElementDescription)
        let slider = app.sliders["Page"]
        expect(slider)
        XCTAssertEqual(
            slider.value as? String,
            app.readerPosition.label.replacingOccurrences(of: " / ", with: " of "))
        expectSingleMenu("Reading Mode")
        XCTAssertEqual(app.buttons["Reading Mode"].firstMatch.value as? String, "Left to Right")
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

    func testModeSelection() {
        openReader()
        expect(app.readerPosition)

        showChrome()
        tap(app.readerAction("Reading Mode"))
        tap(app.menuItem("Vertical"))
        XCTAssertEqual(app.buttons["Reading Mode"].firstMatch.value as? String, "Vertical")

        showChrome()
        tap(app.readerAction("Reading Mode"))
        expect(app.menuItem("Vertical"))
        XCTAssertTrue(app.menuItem("Vertical").isSelected)
        XCTAssertFalse(app.menuItem("Left to Right").isSelected)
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
        openReader(hold: ["reader-banner"])
        expect(app.readerPosition)

        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Save to Panels"))
        capture("reader.main.panel-saved-banner", settledOn: app.savedBanner)

        tap(app.savedBanner)
        capture("reader.panel-note.shown", settledOn: app.alerts["Add a Note"])
        tap(app.alerts.buttons["Cancel"])
    }
}

final class ScreenMapReaderIncognito: ScreenMapCase {
    override func launch() {
        app.launchArguments += ["-reader.incognitoMode", "activityOnly", "-reader.tapZone", "off"]
        super.launch()
    }

    func testOverlayAudit() throws {
        openReader()
        expect(app.readerPosition)

        showChrome()
        try app.performAccessibilityAudit(for: .sufficientElementDescription)
        expectSingleMenu("Incognito")
        expectSingleMenu("Reading Mode")
        XCTAssertEqual(
            app.buttons["Incognito"].firstMatch.value as? String, "Not counting your stats")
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

    func testSourcesTwin() {
        openReader(hold: ["comments-twin-sources"])

        openSheet("Switch Source", titled: "Read From", as: "reader.sources.twin-sources")
    }

    func testComments() {
        openReader(hold: ["comments-unsupported"])
        expect(app.readerPosition)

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

        tap(springboard.alerts.firstMatch.buttons["Don\u{2019}t Allow"].firstMatch)
        capture("reader.save-result.failed", settledOn: app.alerts.firstMatch)
    }
}
