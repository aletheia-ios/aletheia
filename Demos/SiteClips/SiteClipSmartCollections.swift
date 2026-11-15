//
//  SiteClipSmartCollections.swift
//  Demos
//
//  Created by Angelo Carasig on 12/11/2026.
//

import XCTest

final class SiteClipSmartCollections: SiteClipCase {
    func testSmartCollections() {
        launch(.populated)
        tap(app.tab("Library"))
        expect(app.libraryCard)

        step("smart-collections") {
            pause()
            tap(app.filterButton)
            expect(app.navigationBars["Filters"])
            pause()

            tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Unread Chapters'")).firstMatch)
            expect(app.buttons["Save as Smart Collection"])
            pause(2)

            tap(app.buttons["Save as Smart Collection"])
            tap(app.textFields["Name"])
            app.textFields["Name"].typeText("Catch Up")
            pause(2)

            tap(app.buttons["Create"].firstMatch)
            expect(app.navigationBars["Filters"])
            pause(2)

            tap(app.buttons["Clear All"])
            tap(app.sheetClose)
            expectAbsent(app.navigationBars["Filters"])

            tap(app.hopperPicker)
            expect(app.buttons["New Collection"])
            pause()

            tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Catch Up'")).firstMatch)
            expect(app.libraryCard)
            pause(3)

            tap(app.hopperPicker)
            expect(app.buttons["New Collection"])
            tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Uncategorised'")).firstMatch)
            expect(app.libraryCard)
            pause()
        }
    }
}
