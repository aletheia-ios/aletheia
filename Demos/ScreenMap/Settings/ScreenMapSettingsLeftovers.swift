//
//  ScreenMapSettingsLeftovers.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

extension ScreenMapCase {
    func openMoveQueue(
        hold: [String] = [], fault: [String] = [], mode: ScreenMapMode = .populated
    ) {
        launch(mode, hold: hold, fault: fault)

openDoor("Backup & Transfer")
        tap(app.text("Move Series"))
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS ' Series, ' AND enabled == true")).firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'How to Move'")).firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sources'")).firstMatch)
        pickSourceAndStart()
    }

    func pickSourceAndStart() {
        tap(app.scrollViews.firstMatch.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Paris'")).firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Start'")).firstMatch)
    }

    func labelled(_ clause: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label \(clause)")).firstMatch
    }

    var moreMenu:XCUIElement { app.buttons["More"].firstMatch }

    func searchFirstRow() {
        tap(app.text("Tap to Search"))
    }
}

final class ScreenMapSettingsLeftQueue: ScreenMapCase {
    func testIdle() {
        openMoveQueue()
        capture("settings.migration.queue.idle", settledOn: app.text("Tap to Search"))
    }

    func testMenuProgressClose() {
        openMoveQueue()
        expect(app.text("Tap to Search"))
        tap(moreMenu)
        capture("settings.migration.menu.shown", settledOn: app.buttons["Progress"].firstMatch)
        tap(app.buttons["Progress"].firstMatch)
        capture("settings.migration.progress.populated", settledOn: app.sheetClose)
        tap(app.sheetClose)
        tap(app.buttons["Close"].firstMatch)
        capture("settings.migration.close.confirm", settledOn: app.alerts.firstMatch)
    }

    func testSearchConfirm() {
        openMoveQueue()
        expect(app.text("Tap to Search"))
        tap(moreMenu)
        tap(app.buttons["Search Page"].firstMatch)
        capture("settings.migration.search.confirm", settledOn: app.alerts.firstMatch)
    }

    func testFound() {
        openMoveQueue(hold: ["settings-migration-found"])
        searchFirstRow()
        capture("settings.migration.queue.found", settledOn: app.buttons["Save"].firstMatch)

        tap(moreMenu)
        tap(app.buttons["Save Exact Matches"].firstMatch)
        capture("settings.migration.save-exact.confirm", settledOn: app.alerts.firstMatch)
        tap(app.alertCancel)
    }

    func testPicker() {
        openMoveQueue(hold: ["settings-migration-found"])
        searchFirstRow()
        expect(app.buttons["Save"].firstMatch)
        tap(app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' chapters'")).firstMatch)
        capture("settings.migration.picker.populated", settledOn: app.navigationBars["Choose a Match"])
    }

    func testSaved() {
        openMoveQueue(hold: ["settings-migration-found"])
        searchFirstRow()
        tap(app.buttons["Save"].firstMatch)
        tap(labelled("BEGINSWITH 'Saved'"))
        capture("settings.migration.queue.saved", settledOn: labelled("BEGINSWITH 'Saved'"))
    }

    func testSkipped() {
        openMoveQueue(hold: ["settings-migration-notfound"])
        searchFirstRow()
        tap(labelled("== 'Skip'"))
        tap(labelled("BEGINSWITH 'Skipped'"))
        capture("settings.migration.queue.skipped", settledOn: labelled("BEGINSWITH 'Skipped'"))
    }

    func testNotFound() {
        openMoveQueue(hold: ["settings-migration-notfound"])
        searchFirstRow()
        capture("settings.migration.queue.not-found", settledOn: app.text("None of the selected sources had a result for this title."))
    }

    func testRowError() {
        openMoveQueue(fault: ["settings-migration-search"])
        searchFirstRow()
        capture("settings.migration.queue.row-error", settledOn: app.buttons["Try Again"].firstMatch)
    }

    func testSearching() {
        openMoveQueue(hold: ["settings-migration-searching"])
        searchFirstRow()
        capture("settings.migration.queue.searching", settledOn: labelled("== 'Searching'"))
    }
}

final class ScreenMapSettingsLeftRestore: ScreenMapCase {
    private func openRestoreQueue(hold: [String] = [], fault: [String] = []) {
        launch(.populated, hold: hold, fault: fault)

openDoor("Backup & Transfer")
        tap(app.text("From a Tracker"))
        tap(app.staticTexts["AniList"].firstMatch)
        tap(app.any("Sources"))
        pickSourceAndStart()
    }

    func testFailed() {
        openRestoreQueue(fault: ["settings-migration"])
        capture("settings.migration.failed", settledOn: app.buttons["Try Again"].firstMatch)
    }

    func testLoading() {
        openRestoreQueue(hold: ["settings-migration"])
        capture("settings.migration.loading", settledOn: app.text("Loading Series"))
    }
}

final class ScreenMapSettingsLeftSystem: ScreenMapCase {
    func testMoveNoSources() {
        launch(.empty, arguments: ["-AletheiaDemoNoSources", "YES"])

openDoor("Backup & Transfer")
        tap(app.text("Move Series"))
        capture("settings.move.no-sources", settledOn: app.text("No Sources Installed"))
    }

    func testDisconnectedLoading() {
        launch(.populated, hold: ["settings-disconnected"], bare: true)

openDoor("Backup & Transfer")
        tap(app.text("Manage Disconnected Sources"))
        capture("settings.disconnected.loading", settledOn: app.navigationBars.firstMatch)
    }

    func testExporting() {
        launch(.populated, hold: ["settings-backup-exporting"])

openDoor("Backup & Transfer")
        tap(app.text("Create Backup"))
        tap(app.text("Export Library"))

        for term in ["Images stay here", "History follows your library", "Restoring replaces everything"] {
            tap(app.text(term))
        }

        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Export Library'"))
        let lowest = (0..<confirm.count).map { confirm.element(boundBy: $0) }.max { $0.frame.minY < $1.frame.minY }
        tap(lowest ?? confirm.firstMatch)
        capture("settings.backup.export.exporting", settledOn: app.text("Exporting"))
    }

    func testFrozenLoading() {
        launch(.populated, hold: ["settings-collection-failures"])

openDoor("Collections")
        tap(labelled("CONTAINS 'stopped updating'"))
        capture("settings.collections.frozen.loading", settledOn: app.navigationBars.firstMatch)
    }

    func testLogsEmpty() {
        launch(.populated)

openDoor("Logs")
        tap(app.buttons["Log Actions"])
        tap(app.buttons["Clear Logs"])
        tap(app.alerts.buttons["Clear Logs"])
        capture("settings.logs.empty", settledOn: app.text("No Logs Yet"))
    }

    func testLogsStorageWarning() {
        launch(.populated, hold: ["logs-storage-warning"])

openDoor("Logs")
        capture("settings.logs.storage-warning", settledOn: app.text("Some logs couldn't be saved"))
    }

    func testLogsExport() {
        launch(.populated)

openDoor("Logs")
        tap(app.buttons["Log Actions"])
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Export'")).firstMatch)
        capture("settings.logs.export.shown", settledOn: app.navigationBars.firstMatch)
    }

    func testPerformance() {
        launch(.populated, hold: ["settings-performance-demo"])

openDoor("Performance")
        capture("settings.performance.populated", settledOn: app.text("Peak Memory"))
        tap(app.buttons["Share Reports"])
        capture("settings.performance.share.shown", settledOn: app.otherElements["ActivityListView"])
    }

    func testPerformanceFailure() {
        launch(.populated, hold: ["settings-performance-demo"], fault: ["settings-performance"])

openDoor("Performance")
        tap(app.buttons["Share Reports"])
        capture("settings.performance.failure.error", settledOn: app.alerts.firstMatch)
    }

    func testStoragePurge() {
        launch(.populated, hold: ["storage-browsed"])

openDoor("Storage")
        tap(app.text("Clear Browsed Series"))
        capture("settings.storage.purge.confirm", settledOn: app.alerts.firstMatch)
    }

    func testStorageFailure() {
        launch(.populated, hold: ["storage-browsed"], fault: ["storage-purge"])

openDoor("Storage")
        tap(app.text("Clear Browsed Series"))
        tap(app.alerts.buttons["Clear"])
        capture("settings.storage.failure.error", settledOn: app.alerts.firstMatch)
    }

    func testTokenError() {
        launch(.populated, fault: ["settings-tracking"], trackers: "mangabaka:absent")

openDoor("Tracking")
        tap(app.buttons["Connect MangaBaka"])
        app.typeText("mb-demotoken123")
        tap(app.buttons.matching(NSPredicate(format: "label == 'Connect'")).allElementsBoundByIndex.last ?? app.buttons["Connect"])
        capture("settings.tracking.token.error", settledOn: labelled("CONTAINS[c] 'Couldn'"))
    }

    func testConnectFailure() {
        launch(.populated, fault: ["settings-tracking"], trackers: "anilist:absent")

openDoor("Tracking")
        tap(app.buttons["Connect AniList"])
        capture("settings.tracking.failure.error", settledOn: app.alerts.firstMatch)
    }

    func testTokenHelp() {
        launch(.populated, trackers: "mangabaka:absent")

openDoor("Tracking")
        tap(app.buttons["Connect MangaBaka"])
        tap(app.any("Open Account Settings"))
        capture("settings.tracking.token-help.shown", settledOn: safariWindow)
    }

    func testSourceWebsite() {
        launch(.populated)

openDoor("Manage Sources")
        tap(app.text("Paris"))
        let website = app.any("Website, paris.example")
        expect(website)
        website.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        capture("settings.sources.detail.website.shown", settledOn: safariWindow)
    }

    func testSourcesFailure() {
        launch(.populated, fault: ["settings-sources"])

openDoor("Manage Sources")
        tap(app.text("Paris"))
        app.swipeUp()
        tap(app.buttons["Remove Source"])
        tap(app.alerts.buttons["Remove"])
        capture("settings.sources.detail.failure.error", settledOn: app.alerts.firstMatch)
    }
}
