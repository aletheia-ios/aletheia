//
//  ScreenMapLibraryFilters.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapLibraryFilters: ScreenMapCase {
    private func openFilters() {
        launch(.populated)

        tap(app.tab("Library"))
        expect(app.libraryCard)

        tap(app.filterButton)
        expect(app.navigationBars["Filters"])
    }

    func testTabs() {
        openFilters()

        capture("library.filter.reading", settledOn: app.filterTab("Reading"))

        tap(app.filterTab("Content"))
        capture("library.filter.content", settledOn: app.filterTab("Content"))
    }

    func testSourcesTab() {
        openFilters()

        let tab = app.buttons.matching(NSPredicate(format: "label == 'Sources' AND identifier != 'plus.square.dashed'")).firstMatch
        tap(tab)
        expect(app.text("Sources"))
        expectAbsent(app.buttons["Explicit"])
        capture("library.filter.sources", settledOn: app.text("Sources"))
    }

    func testPeopleTab() {
        openFilters()

        tap(app.filterTab("People"))
        expect(app.text("Scanlators"))
        expectAbsent(app.buttons["Explicit"])
        capture("library.filter.people", settledOn: app.text("Authors"))
    }

    func testActive() {
        openFilters()

        tap(app.firstChip)
        capture("library.filter.active", settledOn: app.buttons["Save as Smart Collection"])
    }

    func testChipMenu() {
        openFilters()

        app.firstChip.press(forDuration: 1)
        capture("library.filter.chip-menu", settledOn: app.any("Exclude"))
    }

    func testSmartForm() {
        openFilters()

        tap(app.firstChip)
        tap(app.buttons["Save as Smart Collection"])
        capture("library.filter.smart-form", settledOn: app.textFields["Name"])
    }

    func testSearching() {
        openFilters()

        tap(app.textFields["Find a filter"])
        app.textFields["Find a filter"].typeText("a")
        capture("library.filter.searching", settledOn: app.firstChip)
    }

    func testNoResults() {
        openFilters()

        tap(app.textFields["Find a filter"])
        app.textFields["Find a filter"].typeText("zzqxj")
        capture("library.filter.no-results", settledOn: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No Results'")).firstMatch)
    }

    func testAllOptions() {
        openFilters()

        tap(app.filterTab("Content"))
        tap(app.showAll)
        capture("library.filter.all-options", settledOn: app.navigationBars.element(boundBy: 0))
    }

    func testAllOptionsNoResults() {
        openFilters()

        tap(app.filterTab("Content"))
        tap(app.showAll)

        let field = app.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH 'Search '")).firstMatch
        tap(field)
        field.typeText("zzqxj")
        capture("library.filter.all-options-no-results", settledOn: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No Results'")).firstMatch)
    }
}
