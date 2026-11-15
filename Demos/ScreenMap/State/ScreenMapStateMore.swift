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
        launch(.populated, bare: true, arguments: ["-AletheiaDemoBanner", "failing,stalled,frozen,updates"])

tap(app.tab("Home"))
        let updates = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Updates ready'")).firstMatch
        expect(updates)
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        from.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.27)))
        capture("home.main.banners", settledOn: updates)
    }

    func testActivityBanners() {
        launch(.populated, hold: ["activity-wifi"], trackers: "anilist:expired", bare: true)

tap(app.tab("Activity"))
        capture(
            "activity.main.banners",
            settledOn: app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reconnect'")).firstMatch)
    }

    func testFailuresBySource() {
        launch(.populated, hold: ["failures-two", "failures-tracking"], bare: true)

tap(app.tab("Activity"))
        tap(failingBanner)
        expect(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Retry all'")).firstMatch)
        capture("activity.failures.by-source", settledOn: app.text("Tracking"))
    }

    func testLogsPaused() {
        launch(.populated)

openDoor("Logs")
        expect(app.logRow)
        app.swipeDown()
        capture("settings.logs.paused", settledOn: app.buttons.matching(NSPredicate(format: "label CONTAINS 'Latest'")).firstMatch)
    }

}
