//
//  ScreenMapActivityStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapActivityStaged: ScreenMapCase {
    func testMainFailed() {
        launch(.populated, fault: ["activity"])
        tap(app.tab("Activity"))
        capture("activity.main.failed", settledOn: app.text("Couldn't Load Activity"))
    }

    func testReadingFailed() {
        launch(.populated, fault: ["activity-stats"])
        tap(app.tab("Activity"))
        capture("activity.main.reading-failed", settledOn: app.text("Couldn't Load Reading Activity"))
    }

    func testStorageLoading() {
        launch(.populated, hold: ["downloads-storage"])
        tap(app.tab("Activity"))
        tap(app.activityDownloads)
        capture("activity.downloads.storage-loading", settledOn: app.navigationBars["Downloads"])
    }

    func testStorageFailed() {
        launch(.populated, fault: ["downloads-storage"])
        tap(app.tab("Activity"))
        tap(app.activityDownloads)
        capture("activity.downloads.storage-failed", settledOn: app.text("Couldn't Load Storage"))
    }
}
