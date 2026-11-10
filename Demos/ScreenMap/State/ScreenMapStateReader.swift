//
//  ScreenMapStateReader.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapStateReader: ScreenMapCase {
    private func startTranslating() {
        openReader()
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
        capture("reader.translation.painting", settledOn: app.buttons["Wand"].firstMatch)
    }

    func testTranslationWanding() {
        startTranslating()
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
        app.launchArguments += ["-reader.incognitoMode", "activityOnly"]
        super.launch()
    }

    func testNotice() {
        openReader()
        capture("reader.main.incognito-notice", settledOn: app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'incognito'")).firstMatch)
    }

    func testMenu() {
        openReader()
        expect(app.readerPosition)
        showChrome()
        tap(app.buttons["Incognito"].firstMatch)
        capture("reader.incognito-menu.shown", settledOn: app.menuItem("Turn Off Incognito"))
    }
}
