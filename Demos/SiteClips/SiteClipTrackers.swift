//
//  SiteClipTrackers.swift
//  Demos
//
//  Created by Angelo Carasig on 12/11/2026.
//

import XCTest

final class SiteClipTrackers: SiteClipCase {
    private var banner: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH \"You're at chapter\"")).firstMatch
    }

    func testTrackers() {
        launch(.populated)
        openFirstSeries()

        tapRevealed(app.buttons["tracking.anilist"].firstMatch)
        expect(app.navigationBars["AniList"])
        tap(app.buttons["Decrease"].firstMatch)
        tap(app.buttons["Decrease"].firstMatch)
        tap(app.buttons["Save to AniList"].firstMatch)
        expect(app.element("Synced now"))
        tap(app.buttons["Close"].firstMatch)
        reveal(banner)
        tap(app.back)
        expect(app.libraryCard)

        step("trackers") {
            pause(5)
            tap(app.libraryCard)
            reveal(banner)
            tap(banner)
            expect(app.alerts.firstMatch)
            pause(3)

            tap(app.alerts.buttons["Update"].firstMatch)
            expectAbsent(app.alerts.firstMatch)
            expect(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'synced'")).firstMatch)
            pause()
            tap(app.back)

            openDoor("Backup & Transfer")
            tap(app.text("From a Tracker"))
            expect(app.staticTexts["AniList"].firstMatch)
            pause()
            tap(app.staticTexts["AniList"].firstMatch)
            tap(app.any("Sources"))
            tap(app.text("Berlin"))
            tap(app.text("London"))
            pause()

            tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Restoring'")).firstMatch)
            expectAbsent(app.text("Fetching your list from AniList."))
            pause(3)

            tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Already Linked'")).firstMatch)
            pause(5)

            tap(app.sheetClose)
            tap(app.alerts.buttons["End Session"])
            expectAbsent(app.alerts.firstMatch)
            tap(app.tab("Library"))
            expect(app.libraryCard)
            pause()
        }
    }
}
