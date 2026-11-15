//
//  ScreenMapStateReader.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapStateReader: ScreenMapCase {
    private func startTranslating(hold: [String] = []) {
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

    func testShare() {
        openReader()
        expect(app.readerPosition)
        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Share"))
        capture("reader.share.system-sheet", settledOn: app.otherElements["ActivityListView"])
    }

    func testTapZonesFlash() {
        openReader()
        capture("reader.main.tap-zones-flash", settledOn: app.readerPosition)
    }

    func testTranslationPainting() {
        startTranslating()
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.58, dy: 0.34))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.44))
        from.press(forDuration: 0.1, thenDragTo: to)
        let undo = app.buttons["Undo"].firstMatch
        let drawn = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: undo)
        XCTAssertEqual(XCTWaiter().wait(for: [drawn], timeout: 20), .completed, "stroke never drawn")
        capture("reader.translation.painting", settledOn: undo)
    }

    func testTranslationWanding() {
        startTranslating(hold: ["wand-running"])
        tap(app.buttons["Wand"].firstMatch)
        capture("reader.translation.wanding", settledOn: app.buttons["Wand"].firstMatch)
    }

    func testTranslationOptions() {
        startTranslating()
        tap(app.buttons["Translation Settings"].firstMatch)
        capture("reader.translation-options.populated", settledOn: app.navigationBars.firstMatch)
    }

}

final class ScreenMapStateReaderIncognito: ScreenMapCase {
    override func launch() {
        app.launchArguments += ["-reader.incognitoMode", "activityOnly", "-reader.tapZone", "off"]
        super.launch()
    }

    func testNotice() {
        openReader()
        expectAbsent(app.tapZoneMark)
        capture("reader.main.incognito-notice", settledOn: app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Incognito,' AND elementType != %d", XCUIElement.ElementType.button.rawValue)).firstMatch)
    }

    func testMenu() {
        openReader()
        expect(app.readerPosition)
        showChrome()
        tap(app.buttons["Incognito"].firstMatch)
        capture("reader.incognito-menu.shown", settledOn: app.menuItem("Turn Off Incognito"))
    }
}
