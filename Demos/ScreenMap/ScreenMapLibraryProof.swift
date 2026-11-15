//
//  ScreenMapLibraryProof.swift
//  Demos
//
//  Created by Angelo Carasig on 6/11/2026.
//

import XCTest

final class ScreenMapLibraryProof: ScreenMapCase {
    func testPopulatedSheetAndMenu() {
        launch(.populated)

        tap(app.tab("Library"))
        capture("library.main.populated", settledOn: app.libraryCard)

        tap(app.sortPill)
        capture("library.sort.sheet", settledOn: app.sheetClose)
        tap(app.sheetClose)
        expectAbsent(app.sheetClose)

        app.libraryCard.press(forDuration: 1)
        capture("library.card.context-menu", settledOn: app.seriesMenuItem)
    }

    func testEmpty() {
        launch(.empty)

        tap(app.tab("Library"))
        capture("library.main.empty", settledOn: app.buttons["Browse Sources"])
    }

    func testLoading() {
        launch(.loading)

        tap(app.tab("Library"))
        capture("library.main.loading", settledOn: app.navigationBars.firstMatch)
    }

    func testOffline() {
        launch(.offline)

        tap(app.tab("Search"))
        tap(app.searchFields.firstMatch)
        app.searchFields.firstMatch.typeText("\(app.unrecordedQuery)\n")
        capture("search.global.section-failed", settledOn: app.buttons["Try Again"].firstMatch)
    }
}
