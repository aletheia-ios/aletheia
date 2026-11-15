//
//  ScreenMapStateTrackers.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapStateTrackers: ScreenMapCase {
    override func tearDown() {
        safari.terminate()
        super.tearDown()
    }

    private var more: XCUIElement {
        app.buttons["More"].firstMatch
    }

    private var safari: XCUIApplication {
        XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    }

    func testConnected() {
        launch(.populated)

openDoor("Tracking")
        capture("settings.tracking.connected", settledOn: app.staticTexts["mirae"].firstMatch)
    }

    func testAccountMenu() {
        launch(.populated)

openDoor("Tracking")
        tap(more)
        capture("settings.tracking.account.shown", settledOn: app.menuButton("Sign In Again"))
    }

    func testDisconnect() {
        launch(.populated)

openDoor("Tracking")
        tap(more)
        tap(app.menuButton("Disconnect"))
        capture("settings.tracking.disconnect.confirm", settledOn: app.alerts.firstMatch)
    }

    func testNeedsSignIn() {
        launch(.populated, trackers: "myanimelist:expired")

openDoor("Tracking")
        capture("settings.tracking.needs-sign-in", settledOn: app.exactly("Sign In MyAnimeList"))
    }

    func testExpiredMenu() {
        launch(.populated, trackers: "myanimelist:expired")

openDoor("Tracking")
        app.staticTexts["Sign in again to keep tracking"].firstMatch.press(forDuration: 1)
        capture("settings.tracking.expired.shown", settledOn: app.menuButton("Disconnect"))
    }

    func testDetailsNeedsSignIn() {
        launch(.populated, trackers: "anilist:expired")

openFirstSeries()
        let note = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Sign in again'")).firstMatch
        reveal(note)
        capture("details.tracking.needs-sign-in", settledOn: note)
    }

    func testProfileLink() {
        launch(.populated)

openDoor("Tracking")
        tap(more)
        tap(app.buttons["View on AniList"].firstMatch)
        capture("settings.tracking.profile-link.shown", settledOn: safari.windows.firstMatch)
    }
}
