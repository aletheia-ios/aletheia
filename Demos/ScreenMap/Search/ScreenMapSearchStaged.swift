//
//  ScreenMapSearchStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSearchStaged: ScreenMapCase {
    func testSourceLoading() {
        launch(.populated, hold: ["search-source"])
        tap(app.tab("Sources"))
        tap(app.sourceRow)
        tap(app.sourceSearchButton)
        tap(app.searchFields.firstMatch)
        app.searchFields.firstMatch.typeText("\(app.seriesQuery)\n")
        capture("search.source.loading", settledOn: app.refineButton)
    }

    func testSeriesSheetLoading() {
        launch(.populated, hold: ["search-sections"])
        tap(app.tab("Sources"))
        tap(app.textFields.firstMatch)
        app.textFields.firstMatch.typeText(app.seriesQuery)
        tap(
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Search every source'"))
                .firstMatch)
        capture("search.series-sheet.loading", settledOn: app.navigationBars[app.seriesQuery])
    }

    func testSettingsLoading() {
        launch(.populated, hold: ["settings-sources"])
        tap(app.tab("Search"))
        tap(app.buttons["gearshape"].firstMatch)
        capture("search.settings.loading", settledOn: app.navigationBars.firstMatch)
    }
}
