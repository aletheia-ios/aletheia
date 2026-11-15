//
//  ScreenMapStateSystem.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapStateSystem: ScreenMapCase {
    override func tearDown() {
        safari.terminate()
        super.tearDown()
    }

    private var safari: XCUIApplication {
        XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    }

    func testMobileData() {
        launch(.populated, arguments: ["-AletheiaDemoAskMobileData", "YES"])

capture("app.mobile-data.alert", settledOn: app.alerts.firstMatch)
    }

    func testAcknowledgementsLink() {
        launch(.populated)

openDoor("Acknowledgements")
        tap(app.any("anilist.co"))
        capture("settings.acknowledgements.link.shown", settledOn: safari.windows.firstMatch)
    }

    func testChapterBrowser() {
        launch(.populated)

openFirstSeries()
        let row = app.anyChapterRow
        reveal(row)
        row.press(forDuration: 1)
        tap(app.menuItem("Open in Browser"))
        capture("details.system.safari", settledOn: safari.windows.firstMatch)
    }

    func testDisconnected() {
        launch(.populated, bare: true)

openDoor("Backup & Transfer")
        tap(app.text("Manage Disconnected Sources"))
        capture("settings.disconnected.populated", settledOn: app.text("Disconnected Sources"))
    }
}
