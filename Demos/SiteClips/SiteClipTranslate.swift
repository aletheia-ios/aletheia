//
//  SiteClipTranslate.swift
//  Demos
//
//  Created by Angelo Carasig on 12/11/2026.
//

import XCTest

final class SiteClipTranslate: SiteClipCase {
    private func openJapaneseChapter() {
        launch(.populated, arguments: ["-translation.brush", "9"])
        openSeries("Kunon the Sorceror Can See")
        reveal(app.sortChapters)

        let showAll = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show All'")).firstMatch
        tapRevealed(showAll)
        expectAbsent(showAll)

        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chapter 13.5, ' AND label CONTAINS '🇯🇵'")).firstMatch
        reveal(row)
        tap(row)
    }

    func testTranslate() {
        openJapaneseChapter()
        expect(app.readerPosition)
        expectAbsent(app.tapZoneMark)

        if app.readerSettings.isHittable {
            app.readerCenter.tap()
            expectAbsent(app.readerSettings)
        }

        step("translate") {
            pause()
            app.readerCenter.tap()
            expect(app.readerSettings)
            tap(app.readerAction("Translate"))

            for term in ["Double tap to turn pages", "Translations can be wrong", "Nothing is saved"] {
                tap(app.text(term))
            }

            tap(app.buttons["Start Translating"].firstMatch)
            expect(app.buttons["Translation Settings"].firstMatch)

            let engine = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Apple' OR label BEGINSWITH 'Google'")).firstMatch
            tap(engine)
            expect(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'DeepL'")).firstMatch)
            tap(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Google'")).firstMatch)

            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.852, dy: 0.228))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.852, dy: 0.305))
            from.press(forDuration: 0.1, thenDragTo: to)

            let clear = app.buttons["Clear Translations"].firstMatch
            let painted = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: clear)
            XCTAssertEqual(XCTWaiter().wait(for: [painted], timeout: 20), .completed, "bubble never painted")
            pause()

            tap(app.buttons["Translation List"].firstMatch)
            expect(app.navigationBars["Translations"])
            pause()
            tap(app.sheetClose)
            expectAbsent(app.navigationBars["Translations"])

            tap(clear)
            tap(app.buttons["xmark"].firstMatch)
            expectAbsent(app.buttons["Translation Settings"].firstMatch)
            pause()
        }
    }
}
