//
//  ScreenMapActivityRefresh.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapActivityRefresh: ScreenMapCase {
    private var updatesRow: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'New Chapters'")).firstMatch
    }

    private var failedLink: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'be checked'")).firstMatch
    }

    private func openUpdates(_ mode: ScreenMapMode, hold: [String] = []) {
        launch(mode, hold: hold)

        tap(app.tab("Activity"))
        tap(updatesRow)
        expect(app.navigationBars["New Chapters"])
    }

    func testMainRefreshing() {
        launch(.populated, hold: ["refresh-seed"])

        tap(app.tab("Activity"))
        capture(
            "activity.main.refreshing",
            settledOn: app.buttons.matching(NSPredicate(format: "label CONTAINS 'checking'")).firstMatch)
    }

    func testUpdatesRefreshing() {
        openUpdates(.populated, hold: ["refresh-seed"])

        capture("home.updates.refreshing", settledOn: failedLink)
    }

    func testUpdatesQueueOnly() {
        openUpdates(.empty, hold: ["refresh-seed"])

        capture("home.updates.queue-only", settledOn: failedLink)
    }

    func testUpdatesEmpty() {
        openUpdates(.empty)

        capture("home.updates.empty", settledOn: app.text("No New Chapters"))
    }

    func testFailuresEmpty() {
        openUpdates(.populated, hold: ["refresh-seed"])

        tap(failedLink)
        capture("activity.failures.empty", settledOn: app.text("Everything's Working"))
    }

    func testFailuresBySeries() {
        launch(.populated, hold: ["refresh-seed", "failures-two"], bare: true)

        tap(app.tab("Activity"))
        tap(updatesRow)
        tap(failedLink)
        tap(app.buttons["By Series"].firstMatch)
        capture("activity.failures.by-series", settledOn: app.buttons["By Series"].firstMatch)
    }

    func testFailuresFailed() {
        launch(.populated, hold: ["refresh-seed"], fault: ["failures"])

        tap(app.tab("Activity"))
        tap(updatesRow)
        tap(failedLink)
        capture("activity.failures.failed", settledOn: app.text("Couldn't Load Failures"))
    }

    func testFailuresLoading() {
        launch(.populated, hold: ["refresh-seed", "failures"])

        tap(app.tab("Activity"))
        tap(updatesRow)
        tap(failedLink)
        capture("activity.failures.loading", settledOn: app.navigationBars["Failures"])
    }

    func testBackgroundRefreshOff() {
        launch(.populated, hold: ["refresh-bg-off"], arguments: ["-refresh.automatic", "YES"])

        tap(app.tab("Home"))
        tap(app.buttons["Settings"].firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chapter Updates'")).firstMatch)
        expect(app.switches["Check Automatically"].firstMatch)
        capture("activity.refresh-settings.bg-refresh-off", settledOn: app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Background App Refresh is off'"))
                .firstMatch)
    }
}
