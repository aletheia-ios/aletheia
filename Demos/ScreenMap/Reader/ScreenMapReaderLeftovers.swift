//
//  ScreenMapReaderLeftovers.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

extension ScreenMapCase {
    var safariWindow: XCUIElement {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 30), "never appeared: Safari")

        return safari.windows.firstMatch
    }

    func openComments(hold: [String], fault: [String] = []) {
        openReader(hold: hold, fault: fault)
        expect(app.readerPosition)

        showChrome()
        tap(app.readerAction("Comments"))
    }

    func reachSeparator(settledOn text: String) {
        openReaderAtEnd()

        app.swipeLeft()
        expect(app.text(text))
    }

    func openReaderAtEnd() {
        expect(app.readerPosition)

        showChrome()
        app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 1)
        expect(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "([0-9]+) / \\1")).firstMatch)

        app.readerCenter.tap()
        expectAbsent(app.readerSettings)
    }

    func startTranslation(hold: [String] = []) {
        openReader(hold: hold)
        expect(app.readerPosition)

        showChrome()
        tap(app.readerAction("Translate"))

        for term in ["Double tap to turn pages", "Translations can be wrong", "Nothing is saved"] {
            tap(app.text(term))
        }

        tap(app.buttons["Start Translating"].firstMatch)
        expect(app.buttons["Translation Settings"].firstMatch)
    }
}

final class ScreenMapReaderLeftComments: ScreenMapCase {
    func testPopulated() {
        openComments(hold: ["comments-demo"])

        capture("reader.comments.populated", settledOn: app.text("mirae"))
    }

    func testEmpty() {
        openComments(hold: ["comments-demo-empty"])

        capture("reader.comments.empty", settledOn: app.text("No Comments Yet"))
    }

    func testFailed() {
        openComments(hold: ["comments-demo"], fault: ["reader-comments"])

        capture("reader.comments.failed", settledOn: app.couldnt)
    }

    func testUnavailable() {
        openComments(hold: ["reader-slots-empty"])

        capture("reader.comments.unavailable", settledOn: app.text("No Comments"))
    }

    func testBrowser() {
        openComments(hold: ["comments-demo"])

        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'more repl'")).firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'more repl'")).firstMatch)
        capture("reader.comments.browser", settledOn: safariWindow)

        XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").terminate()
        app.terminate()
    }

    func testCollapsed() {
        openComments(hold: ["comments-demo"])

        tap(app.buttons["Hide replies"].firstMatch)
        capture("reader.comments.collapsed", settledOn: app.buttons["Show 2 replies"].firstMatch)
    }

    func testFetchedReplies() {
        openComments(hold: ["comments-demo"])

        tap(app.buttons["9 more replies"].firstMatch)
        capture("reader.comments.fetched-replies", settledOn: app.text("aster"))
    }

    func testTwinSources() {
        openComments(hold: ["comments-demo", "comments-twin-sources"])

        capture(
            "reader.comments.twin-sources",
            settledOn: app.buttons["Tokyo, mirror.example"].firstMatch)
    }
}

final class ScreenMapReaderLeftSeparators: ScreenMapCase {
    func testFailed() {
        openReader(chapter: 9)
        reachSeparator(settledOn: "Finished")

        capture("reader.separator.failed", settledOn: app.buttons["Try Again"].firstMatch)
    }

    func testUpNext() {
        openReader()
        reachSeparator(settledOn: "Finished")

        capture("reader.separator.up-next", settledOn: app.text("Finished"))
    }

    func testCaughtUp() {
        openReader(hold: ["separator-caught-up"])
        reachSeparator(settledOn: "You're all caught up")

        capture("reader.separator.caught-up", settledOn: app.text("You're all caught up"))
    }

    func testStart() {
        openReader(hold: ["separator-start"])
        reachSeparator(settledOn: "Start of series")

        capture("reader.separator.start-of-series", settledOn: app.text("Start of series"))
    }

    func testTrackers() {
        openReader(hold: ["separator-trackers"])
        reachSeparator(settledOn: "AniList")

        capture("reader.separator.trackers", settledOn: app.text("AniList"))
    }

    func testGap() {
        openReader(hold: ["separator-gap"])
        reachSeparator(settledOn: "Finished")
        capture("reader.separator.gap", settledOn: app.text("Finished"))

        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'unavailable'")).firstMatch)
        capture("reader.gap.shown", settledOn: app.sheetClose)
    }
}

final class ScreenMapReaderLeftSheets: ScreenMapCase {
    func testChaptersEmpty() {
        openReader(hold: ["reader-slots-empty"])
        expect(app.readerPosition)

        showChrome()
        tap(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chapter '")).firstMatch)
        capture("reader.chapters.empty", settledOn: app.text("No Chapters"))
    }

    func testSourcesEmpty() {
        openReader(hold: ["reader-slots-empty"])
        expect(app.readerPosition)

        showChrome()
        tap(app.readerAction("Switch Source"))
        capture("reader.sources.empty", settledOn: app.text("No Sources"))
    }

    func testLiveText() {
        openReader()
        expect(app.readerPosition)

        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Select Text"))
        capture("reader.page.live-text", settledOn: app.windows.firstMatch)
    }

    func testAutoAdvance() {
        openReader()
        expect(app.readerPosition)

        showChrome()

        for _ in 0..<3 { app.swipeLeft() }

        expect(app.text("4 / 37"))

        tap(app.readerAction("Reading Mode"))
        tap(app.menuItem("Left to Right"))

        showChrome()
        tap(app.readerAction("Auto Scroll"))
        expect(app.readerAction("Pause Auto Scroll"))

        app.readerCenter.tap()
        expectAbsent(app.readerSettings)
        capture("reader.main.auto-advance-countdown", settledOn: app.windows.firstMatch)
    }
}

final class ScreenMapReaderLeftTranslation: ScreenMapCase {
    func testMarkersEmpty() {
        startTranslation(hold: ["translation-list"])

        tap(app.buttons["Translation List"].firstMatch)
        capture("reader.translation-markers.empty", settledOn: app.text("No Translations Yet"))
    }

    func testEngines() {
        startTranslation()

        tap(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Apple'")).firstMatch)
        capture("reader.translation-engines.populated", settledOn: app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'DeepL'")).firstMatch)
    }

    func testLanguageMenu() {
        startTranslation()

        tap(app.buttons["Translation Settings"].firstMatch)
        tap(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Automatic'")).firstMatch)
        capture("reader.translation-options.language-menu", settledOn: app.menuItem("Automatic"))
    }

    func testMarkersPopulated() {
        startTranslation()

        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.35))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: to)

        tap(app.buttons["Translation List"].firstMatch)
        capture("reader.translation-markers.populated", settledOn: app.navigationBars["Translations"])
    }

    private func paintBubble() {
        startTranslation()

        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.35))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: to)
    }

    func testBubbles() {
        paintBubble()

        let clear = app.buttons["Clear Translations"].firstMatch
        let painted = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: clear)
        XCTAssertEqual(XCTWaiter().wait(for: [painted], timeout: 20), .completed, "bubble never painted")
        capture("reader.translation.bubbles", settledOn: clear)
    }

    func testBubbleMenu() {
        paintBubble()

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.425)).tap()
        capture("reader.translation.bubble-menu", settledOn: app.buttons["Try Again"].firstMatch)
    }
}
