//
//  ScreenMapBookmarksList.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapBookmarksList: ScreenMapCase {
    func testEmpty() {
        launch(.empty)

        tap(app.tab("Activity"))
        tap(app.savedPanelsRow)
        capture("bookmarks.list.empty", settledOn: app.staticTexts["No Saved Panels Yet"])
    }

    func testLoading() {
        launch(.populated, hold: ["bookmarks"])

        tap(app.tab("Activity"))
        tap(app.savedPanelsRow)
        capture("bookmarks.list.loading", settledOn: app.navigationBars["Saved Panels"])
    }
}
