//
//  ScreenMapSettingsSources.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSettingsSources: ScreenMapCase {
    func testList() {
        launch()
        openDoor("Manage Sources")
        capture("settings.sources.populated", settledOn: app.text("MangaDex"))

        app.scrollViews.firstMatch.swipeDown()
        tap(app.searchFields.firstMatch)
        app.searchFields.firstMatch.typeText("zzzqqq")
        capture("settings.sources.no-results", settledOn: app.text("No Results for \"zzzqqq\""))
    }

    func testDetail() {
        launch()
        openDoor("Manage Sources")
        tap(app.text("MangaDex"))
        capture("settings.sources.detail.populated", settledOn: app.navigationBars["MangaDex"])

        app.swipeUp()
        tap(app.buttons["Remove Source"])
        capture("settings.sources.detail.remove.confirm", settledOn: app.alerts.firstMatch)
        tap(app.alertCancel)
    }
}
