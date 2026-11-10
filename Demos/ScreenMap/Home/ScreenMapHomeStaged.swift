//
//  ScreenMapHomeStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapHomeStaged: ScreenMapCase {
    func testError() {
        launch(.populated, fault: ["home"])
        tap(app.tab("Home"))
        capture("home.main.error", settledOn: app.text("Couldn't Load Home"))
    }

    func testUpdatesLoading() {
        launch(.populated, hold: ["updates"])
        tap(app.tab("Home"))
        expect(app.homeContent)
        tap(app.seeAll)
        capture("home.updates.loading", settledOn: app.navigationBars["New Chapters"])
    }

    func testUpdatesError() {
        launch(.populated, fault: ["updates"])
        tap(app.tab("Home"))
        expect(app.homeContent)
        tap(app.seeAll)
        capture("home.updates.error", settledOn: app.text("Couldn't Load New Chapters"))
    }
}
