//
//  ScreenMapSettingsSourceStates.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapSettingsSourceStates: ScreenMapCase {
    override func tearDown() {
        XCUIApplication(bundleIdentifier: "com.apple.Preferences").terminate()
        super.tearDown()
    }

    func testDetailFailure() {
        launch(.populated, fault: ["settings-sources"])

openDoor("Manage Sources")
        tap(app.text("Sydney"))
        app.swipeUp()
        tap(app.buttons["Remove Source"])
        tap(app.alerts.firstMatch.buttons["Remove"])
        capture("settings.sources.detail.failure.error", settledOn: app.alerts.firstMatch.buttons["OK"])
    }

    func testImportLeaveConfirm() {
        launch(.populated, hold: ["backup-ghost"])

openDoor("Backup & Transfer")
        tap(app.text("Restore from Backup"))
        tap(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'demo-library'")).firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Restore'")).firstMatch)
        tap(app.alerts.buttons["Wipe and Restore"])
        expect(app.buttons["Reconnect Sources"].firstMatch)
        let closes = app.buttons.matching(NSPredicate(format: "label == 'Close'"))
        closes.element(boundBy: closes.count - 1).tap()
        capture("settings.backup.import.leave.confirm", settledOn: app.alerts.firstMatch.buttons["Leave for Now"])
    }

    func testIosSettings() {
        launch(.populated, hold: ["refresh-bg-off"], arguments: ["-refresh.automatic", "YES"])

tap(app.tab("Home"))
        tap(app.buttons["Settings"].firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chapter Updates'")).firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Background App Refresh is off'")).firstMatch)
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        capture("system.ios-settings.shown", settledOn: settings.navigationBars.firstMatch)
    }
}
