//
//  ScreenMapSearchSource.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSearchSource: ScreenMapCase {
    private func openSourceSearch() {
        tap(app.tab("Sources"))
        tap(app.sourceRow)
        tap(app.sourceSearchButton)
    }

    private func openRecordedSourceSearch() {
        tap(app.tab("Sources"))
        tap(app.sourceRow(named: "Melbourne"))
        tap(app.sourceSearchButton)
    }

    private func search(_ query: String) {
        tap(app.searchFields.firstMatch)
        app.searchFields.firstMatch.typeText("\(query)\n")
    }

    func testResults() {
        launch(.populated)
        openRecordedSourceSearch()
        search(app.recordedQuery)
        expectAbsent(app.text("Type to search, or refine to browse."))
        capture("search.source.results", settledOn: app.sortButton)
    }

    func testLoadingMore() {
        launch(.populated, hold: ["search-more"])
        openRecordedSourceSearch()
        search(app.recordedQuery)
        expect(app.sortButton)

        let spinner = app.descendants(matching: .any)["search.loading-more"]

        for _ in 0..<12 where !spinner.exists || spinner.frame.minY > app.frame.height - 160 {
            app.swipeUp()
        }

        capture("search.source.results-loading-more", settledOn: spinner)
    }

    func testResultsBlurred() {
        launch(.populated)
        tap(app.tab("Sources"))
        expect(app.sourceRow)

        for _ in 0..<6 where !app.sourceRow(named: "Osaka").isHittable {
            app.swipeUp()
        }

        tap(app.sourceRow(named: "Osaka"))
        tap(app.sourceSearchButton)
        search("witch")
        capture("search.source.results-blurred", settledOn: app.buttons["Reveal"].firstMatch)
    }

    func testLoading() {
        launch(.populated, hold: ["network"])
        openRecordedSourceSearch()
        search(app.recordedQuery)
        capture("search.source.loading", settledOn: app.sortButton)
    }

    func testEmpty() {
        launch(.populated)
        openRecordedSourceSearch()
        search(app.emptyQuery)
        capture("search.source.empty", settledOn: app.noResults)
    }

    func testFiltersActive() {
        launch(.populated)
        openSourceSearch()
        tap(app.refineButton)
        tap(app.segmentedControls.firstMatch.buttons.element(boundBy: 1))
        capture("search.source.refine.filters-active", settledOn: app.buttons["Clear All"].firstMatch)
    }

    func testIdleRefineAndSort() {
        launch(.populated)
        openSourceSearch()
        capture("search.source.idle", settledOn: app.refineButton)

        tap(app.refineButton)
        capture("search.source.refine.populated", settledOn: app.buttons["Close"].firstMatch)
        tap(app.buttons["Close"].firstMatch)
        expectAbsent(app.navigationBars["Refine"])

        tap(app.sortButton)
        capture("search.source.sort-menu", settledOn: app.buttons["Title (A-Z)"].firstMatch)
    }

    func testFailed() {
        launch(.offline)
        openSourceSearch()
        tap(app.searchFields.firstMatch)
        app.searchFields.firstMatch.typeText("\(app.unrecordedQuery)\n")
        capture("search.source.failed", settledOn: app.buttons["Try Again"].firstMatch)
    }
}
