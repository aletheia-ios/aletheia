//
//  ScreenMapSettingsScreens.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSettingsScreens: ScreenMapCase {
    func testAcknowledgements() {
        launch(.populated)

openDoor("Acknowledgements")
        capture("settings.acknowledgements.populated", settledOn: app.navigationBars["Acknowledgements"])
    }

    func testPerformance() {
        launch(.populated)

openDoor("Performance")
        capture("settings.performance.empty", settledOn: app.navigationBars["Performance"])
    }

    func testTranslations() {
        launch(.populated)

openDoor("Translations")
        capture("settings.translations.populated", settledOn: app.text("Panel Detector"))
    }

    func testRecommendations() {
        launch(.populated)

openDoor("Recommendations")
        capture("settings.recommendations.populated", settledOn: app.navigationBars["Recommendations"])
    }

    func testStorage() {
        launch(.populated)

openDoor("Storage")
        capture("settings.storage.populated", settledOn: app.navigationBars["Storage"])

        tap(app.buttonStarting("Mobile Data"))
        capture("settings.storage.mobile-data.shown", settledOn: app.buttons["Always"].firstMatch)
    }

    func testStorageDeleteAfter() {
        launch(.populated)

openDoor("Storage")
        tap(app.buttonStarting("Delete After Reading"))
        capture("settings.storage.delete-after.shown", settledOn: app.buttons["Right Away"].firstMatch)
    }

    func testLogs() {
        launch(.populated)

openDoor("Logs")
        capture("settings.logs.populated", settledOn: app.navigationBars["Logs"])

        tap(app.buttons["Log Actions"])
        capture("settings.logs.actions.shown", settledOn: app.buttons["Clear Logs"])
        tap(app.buttons["Clear Logs"])
        capture("settings.logs.clear.confirm", settledOn: app.alerts["Clear Logs?"])
        tap(app.alertCancel)
    }

    func testLogFilters() {
        launch(.populated)

openDoor("Logs")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Filter logs'")).firstMatch)
        capture("settings.logs.filters.populated", settledOn: app.navigationBars["Filter Logs"])
    }

    func testLogNoMatches() {
        launch(.populated)

openDoor("Logs")
        tap(app.searchFields.firstMatch)
        app.searchFields.firstMatch.typeText("zzzqqq")
        capture("settings.logs.no-matches", settledOn: app.text("No Matching Logs"))
    }

    func testLogEntry() {
        launch(.populated)

openDoor("Logs")
        tap(app.logRow)
        capture("settings.logs.entry.populated", settledOn: app.navigationBars["Log Entry"])
    }

    func testLogEntryMenu() {
        launch(.populated)

openDoor("Logs")
        expect(app.logRow)
        app.logRow.press(forDuration: 1)
        capture("settings.logs.entry.shown", settledOn: app.buttons["Show Details"])
    }

    func testLogFiltered() {
        launch(.populated)

openDoor("Logs")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Filter logs'")).firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Info'")).firstMatch)
        tap(app.buttons["Close"].firstMatch)
        capture("settings.logs.filtered", settledOn: app.buttons["Clear Filters"].firstMatch)
    }

    func testStorageLoading() {
        launch(.loading)

openDoor("Storage")
        capture("settings.storage.loading", settledOn: app.navigationBars["Storage"])
    }

    func testLogsLoading() {
        launch(.loading)

openDoor("Logs")
        capture("settings.logs.loading", settledOn: app.navigationBars["Logs"])
    }
}
