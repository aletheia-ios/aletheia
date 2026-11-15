//
//  SiteClipMerge.swift
//  Demos
//
//  Created by Angelo Carasig on 11/11/2026.
//

import XCTest

final class SiteClipMerge: SiteClipCase {
    private let merged = "The Regressor and the Blind Saintess"

    func testMerge() {
        launch(.populated)
        openSeries(merged)
        reveal(app.buttons.matching(NSPredicate(format: "label CONTAINS 'PRIMARY'")).firstMatch)
        expect(app.chapterPriority)

        step("merge") {
            pause(1)
            tap(app.buttons.matching(NSPredicate(format: "label == 'More'")).element(boundBy: 1))
            tap(app.menuButton("Change Priority"))
            expect(app.navigationBars["Source Priority"])
            pause(3)
            tap(app.buttons["Cancel"].firstMatch)
            expectAbsent(app.navigationBars["Source Priority"])

            tap(app.chapterPriority)
            tap(app.menuButton("Languages"))
            expect(app.navigationBars["Language Priority"])
            pause(3)
            tap(app.buttons["Cancel"].firstMatch)
            expectAbsent(app.navigationBars["Language Priority"])

            tap(app.chapterPriority)
            tap(app.menuButton("Scanlators"))
            expect(app.navigationBars["Scanlator Priority"])
            pause(3)
            tap(app.buttons["Cancel"].firstMatch)
            expectAbsent(app.navigationBars["Scanlator Priority"])
        }
    }
}
