//
//  ScreenMapSettingsTracking.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSettingsTracking: ScreenMapCase {
    func testTokenSheet() {
        launch()
        openDoor("Tracking")
        capture("settings.tracking.disconnected", settledOn: app.buttons["Connect MangaBaka"])

        tap(app.buttons["Connect MangaBaka"])
        capture("settings.tracking.token.empty", settledOn: app.navigationBars["Connect MangaBaka"])

    }

    func testWebAuth() {
        launch()
        openDoor("Tracking")
        tap(app.buttons["Connect AniList"])
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        capture("settings.tracking.web-auth.shown", settledOn: springboard.alerts.firstMatch)
        springboard.alerts.buttons["Cancel"].firstMatch.tap()
    }
}
