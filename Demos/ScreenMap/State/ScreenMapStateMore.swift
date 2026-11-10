//
//  ScreenMapStateMore.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapStateMore: ScreenMapCase {
    private var failingBanner: XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS \"couldn't update\"")).firstMatch
    }

    func testHomeBanners() {
        launch(.populated, bare: true)
        tap(app.tab("Home"))
        capture("home.main.banners", settledOn: failingBanner)
    }

    func testActivityBanners() {
        launch(.populated, bare: true)
        tap(app.tab("Activity"))
        capture("activity.main.banners", settledOn: failingBanner)
    }

    func testFailuresBySource() {
        launch(.populated, bare: true)
        tap(app.tab("Activity"))
        tap(failingBanner)
        capture("activity.failures.by-source", settledOn: app.buttons["Try Again"].firstMatch)
    }

    func testLogsPaused() {
        launch(.populated)
        openDoor("Logs")
        expect(app.logRow)
        app.swipeDown()
        capture("settings.logs.paused", settledOn: app.buttons.matching(NSPredicate(format: "label CONTAINS 'Latest'")).firstMatch)
    }

}
