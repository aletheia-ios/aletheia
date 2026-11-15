//
//  ScreenMapActivity.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapActivity: ScreenMapCase {
    func testPopulatedAndMetricMenu() {
        launch(.populated)

        tap(app.tab("Activity"))
        capture("activity.main.populated", settledOn: app.activityDownloads)

        app.swipeUp()
        app.swipeUp()
        tap(app.metricButton)
        capture("activity.reading.metric-menu", settledOn: app.buttons["Pages"].firstMatch)
    }

    func testBucketAndSessionMenu() {
        launch(.populated)

        tap(app.tab("Activity"))
        expect(app.activityDownloads)

        let grid = app.any("Reading activity over the last 16 weeks")
        expect(grid)

        grid.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        reveal(app.sessionRow)
        capture("activity.main.bucket-selected", settledOn: app.sessionRow)

        app.sessionRow.press(forDuration: 1)
        capture("activity.reading.session-menu", settledOn: app.buttons["Show Details"].firstMatch)
    }

    func testLoading() {
        launch(.loading)

        tap(app.tab("Activity"))
        capture("activity.main.loading", settledOn: app.navigationBars["Activity"])
    }

    func testReadingEmpty() {
        launch(.empty)

        tap(app.tab("Activity"))
        capture("activity.main.reading-empty", settledOn: app.text("No Reading Activity Yet"))
    }

    func testDownloadsEmpty() {
        launch(.empty)

        tap(app.tab("Activity"))
        tap(app.activityDownloads)
        capture("activity.downloads.empty", settledOn: app.navigationBars["Downloads"])
    }

    func testRefreshSettings() {
        launch(.populated)

        tap(app.tab("Home"))
        tap(app.buttons["Settings"].firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chapter Updates'")).firstMatch)
        capture("activity.refresh-settings.populated", settledOn: app.switches["Check Automatically"])

        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Skip Recently Checked'")).firstMatch)
        capture("activity.refresh-settings.interval-menu", settledOn: app.collectionViews.buttons.firstMatch)
    }

    func testMetadataSettings() {
        launch(.populated)

        tap(app.tab("Home"))
        tap(app.buttons["Settings"].firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Detail Updates'")).firstMatch)
        capture("activity.metadata-settings.populated", settledOn: app.switches["Skip Finished Series"])

        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Automatic Check'")).firstMatch)
        capture("activity.metadata-settings.interval-menu", settledOn: app.collectionViews.buttons.firstMatch)
    }
}
