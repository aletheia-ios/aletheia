//
//  ScreenMapActivityDownloads.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapActivityDownloads: ScreenMapCase {
    private var opensQueue: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Opens the queue'")).firstMatch
    }

    private func openQueue(hold: [String] = []) {
        launch(.populated, hold: ["downloads-seed"] + hold)

        tap(app.tab("Activity"))
        tap(opensQueue)
        expect(app.navigationBars["Downloads"])
    }

    func testMainDownloading() {
        launch(.populated, hold: ["downloads-seed"])

        tap(app.tab("Activity"))
        capture("activity.main.downloading", settledOn: opensQueue)
    }

    func testQueueActive() {
        openQueue()

        capture("activity.downloads.queue-active", settledOn: app.buttons["Remove from queue"].firstMatch)
        capture("activity.downloads.item-failed", settledOn: app.buttons["Retry download"].firstMatch)
    }

    func testExpanded() {
        openQueue()

        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show'")).firstMatch
        tapRevealed(more)
        capture("activity.downloads.expanded", settledOn: app.buttons["Show Less"].firstMatch)
    }

    func testWaitingWifi() {
        openQueue(hold: ["downloads-waiting"])

        capture("activity.downloads.waiting-wifi", settledOn: app.text("Waiting"))
    }

    func testStorageSelected() {
        launch(.populated, hold: ["downloads-seed", "downloads-idle"])

        tap(app.tab("Activity"))
        tap(app.activityDownloads)

        let legend = app.buttons.matching(NSPredicate(format: "label MATCHES '^Potion Witch, [0-9.,]+ [A-Za-z]+$'")).firstMatch
        tapRevealed(legend)
        capture("activity.downloads.storage-selected", settledOn: legend)
    }

    func testIdleAndDelete() {
        launch(.populated, hold: ["downloads-seed", "downloads-idle"])

        tap(app.tab("Activity"))
        tap(app.activityDownloads)
        capture("activity.downloads.idle", settledOn: app.buttons["Delete downloaded chapters"].firstMatch)

        tap(app.buttons["Delete downloaded chapters"].firstMatch)
        capture("activity.downloads.delete-alert", settledOn: app.alerts.firstMatch)
    }
}
