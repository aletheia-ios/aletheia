//
//  ScreenMapBookmarksStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapBookmarksStaged: ScreenMapCase {
    private func openPanel(hold: [String] = [], fault: [String] = []) {
        openReader(hold: hold, fault: fault)
        expect(app.readerPosition)
        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Save to Panels"))
        expect(app.text("Saved to Panels"))
        showChrome()
        tap(app.sheetClose)
        tap(app.back)
        tap(app.tab("Activity"))
        tap(app.savedPanelsRow)
        tap(app.descendants(matching: .any)["panels.tile"].firstMatch)
    }

    func testError() {
        launch(.populated, fault: ["bookmarks"])
        tap(app.tab("Activity"))
        tap(app.savedPanelsRow)
        capture("bookmarks.list.error", settledOn: app.text("Couldn't Load Panels"))
    }

    func testContextLoading() {
        openPanel(hold: ["bookmarks-context"])
        capture("bookmarks.detail.context-loading", settledOn: app.navigationBars.firstMatch)
    }

    func testImageFailure() {
        openPanel(fault: ["bookmarks-image"])
        tap(app.buttons["View panel full screen"].firstMatch)
        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Copy"))
        capture("bookmarks.detail.failure.alert", settledOn: app.alerts.firstMatch)
        tap(app.alerts.buttons["OK"])
    }
}
