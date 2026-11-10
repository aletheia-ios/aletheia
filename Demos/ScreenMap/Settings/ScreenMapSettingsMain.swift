//
//  ScreenMapSettingsMain.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSettingsMain: ScreenMapCase {
    func testMain() {
        launch()
        openSettings()
        capture("settings.main.populated", settledOn: app.door("Reader"))

        tap(app.settingsSearch)
        app.settingsSearch.typeText("backup")
        capture("settings.main.searching", settledOn: app.door("Backup & Transfer"))

        app.settingsSearch.clearAndType("zzzz")
        capture("settings.main.no-results", settledOn: app.text("No Results for \"zzzz\""))
    }

    func testReader() {
        launch()
        openDoor("Reader")
        capture("settings.reader.populated", settledOn: app.navigationBars["Reader"])
    }

    func testChangelog() {
        launch()
        openDoor("Changelog")
        capture("settings.changelog.populated", settledOn: app.navigationBars["Changelog"])
    }

    func testDeveloper() {
        launch()
        openDoor("Developer")
        capture("settings.developer.populated", settledOn: app.navigationBars["Developer"])
    }
}

extension XCUIElement {
    func clearAndType(_ text: String) {
        tap()
        let delete = String(repeating: XCUIKeyboardKey.delete.rawValue, count: (value as? String)?.count ?? 0)
        typeText(delete + text)
    }
}
