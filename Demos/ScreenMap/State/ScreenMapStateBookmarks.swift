//
//  ScreenMapStateBookmarks.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapStateBookmarks: ScreenMapCase {
    private var tile: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Isshiki'")).firstMatch
    }

    private func openSavedPanels() {
        openReader()
        expect(app.readerPosition)
        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Save to Panels"))
        expect(app.text("Saved to Panels"))
        showChrome()
        tap(app.buttons.matching(NSPredicate(format: "label IN {'Close','Done','Back','Exit'}")).firstMatch)
        tap(app.tab("Activity"))
        tap(app.savedPanelsRow)
        expect(tile)
    }

    func testList() {
        openSavedPanels()
        capture("bookmarks.list.populated", settledOn: tile)
    }

    func testTileMenu() {
        openSavedPanels()
        tile.press(forDuration: 1)
        capture("bookmarks.tile.context-menu", settledOn: app.menuItem("Delete"))
        tap(app.menuButton("Delete"))
        capture("bookmarks.tile.delete.alert", settledOn: app.alerts.firstMatch)
    }

    func testNoMatch() {
        openSavedPanels()
        let search = app.searchFields.firstMatch
        tap(search)
        search.typeText("zzzzzz")
        capture("bookmarks.list.no-match", settledOn: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No '")).firstMatch)
    }

    func testDetail() {
        openSavedPanels()
        tap(tile)
        capture("bookmarks.detail.populated", settledOn: app.navigationBars.firstMatch)
    }
}
