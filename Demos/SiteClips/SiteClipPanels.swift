//
//  SiteClipPanels.swift
//  Demos
//
//  Created by Angelo Carasig on 12/11/2026.
//

import XCTest

final class SiteClipPanels: SiteClipCase {
    func testPanels() {
        openReader()
        expect(app.readerPosition)

        if app.readerSettings.isHittable {
            app.readerCenter.tap()
            expectAbsent(app.readerSettings)
        }

        step("panels") {
            pause()
            app.readerCenter.press(forDuration: 1)
            tap(app.menuItem("Save to Panels"))
            tap(app.savedBanner)

            let note = app.alerts["Add a Note"]
            expect(note)
            tap(note.textFields.firstMatch)
            note.textFields.firstMatch.typeText("The quiet before the fight")
            pause()
            tap(note.buttons["Save"])
            expectAbsent(note)

            app.readerCenter.tap()
            expect(app.readerSettings)
            tap(app.sheetClose)
            tap(app.tab("Activity"))
            tap(app.savedPanelsRow)
            tap(app.descendants(matching: .any)["panels.tile"].firstMatch)
            pause()
            tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Open in Reader'")).firstMatch)
            expect(app.readerPosition)
            expectAbsent(app.tapZoneMark)

            if app.readerSettings.isHittable {
                app.readerCenter.tap()
                expectAbsent(app.readerSettings)
            }

            pause()
        }
    }
}
