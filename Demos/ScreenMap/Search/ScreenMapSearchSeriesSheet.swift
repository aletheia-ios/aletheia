//
//  ScreenMapSearchSeriesSheet.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSearchSeriesSheet: ScreenMapCase {
    private func openSheet(_ mode: ScreenMapMode) {
        launch(mode)
        tap(app.tab("Sources"))
        tap(app.textFields.firstMatch)
        app.textFields.firstMatch.typeText(app.recordedQuery)
        tap(
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Search every source'"))
                .firstMatch)
    }

    func testPopulated() {
        openSheet(.populated)
        expectAbsent(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Searching'")).firstMatch)
        capture("search.series-sheet.populated", 
            settledOn: app.staticTexts.matching(
                NSPredicate(format: "label == 'Exact Matches' OR label == 'More Results'")
            ).firstMatch)
    }

    func testLoading() {
        openSheet(.loading)
        capture(
            "search.series-sheet.loading",
            settledOn: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Searching'")).firstMatch)
    }

    func testEmptyAndInSheet() {
        launch(.populated)
        tap(app.tab("Sources"))
        tap(app.textFields.firstMatch)
        app.textFields.firstMatch.typeText(app.emptyQuery)
        tap(
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Search every source'"))
                .firstMatch)
        capture(
            "search.series-sheet.empty",
            settledOn: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No Results'")).firstMatch)

        tap(
            app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Refine this search'"))
                .firstMatch)
        capture(
            "search.global.in-sheet",
            settledOn: app.buttons.matching(NSPredicate(format: "label ENDSWITH 'hidden'")).firstMatch)
    }
}
