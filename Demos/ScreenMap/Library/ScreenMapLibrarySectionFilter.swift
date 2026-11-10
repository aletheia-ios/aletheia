//
//  ScreenMapLibrarySectionFilter.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapLibrarySectionFilter: ScreenMapCase {
    func testEmptyFilteredSection() {
        launch(.populated)
        tap(app.tab("Library"))
        expect(app.libraryCard)
        tap(app.searchFields.firstMatch)
        app.searchFields.firstMatch.typeText("Potion Witch")
        let empty = app.text("No Matching Series")
        reveal(empty)
        capture("library.section.empty-filtered", settledOn: empty)
    }
}
