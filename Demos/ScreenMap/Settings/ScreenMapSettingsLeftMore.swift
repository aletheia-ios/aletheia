//
//  ScreenMapSettingsLeftMore.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapSettingsLeftReplaced: ScreenMapCase {
    private func openReplaced(hold: [String] = ["settings-transfer-open"], claim: Bool = false) {
        launch(.populated, hold: hold, arguments: claim ? ["-AletheiaDemoClaim", "YES"] : [])
        openDoor("Backup & Transfer")
        tap(app.text("Move Off a Replaced Source"))
    }

    func testComingSoon() {
        openReplaced(claim: true)
        capture("settings.replaced.coming-soon", settledOn: app.text("Coming Soon"))
    }

    func testEmpty() {
        openReplaced()
        capture("settings.replaced.empty", settledOn: app.text("No Replaced Sources"))
    }

    func testLoading() {
        openReplaced(hold: ["settings-transfer-open", "settings-replaced"])
        capture("settings.replaced.loading", settledOn: app.navigationBars.firstMatch)
    }

    func testDisconnectedNoSources() {
        launch(.empty, hold: ["settings-transfer-open"], arguments: ["-AletheiaDemoNoSources", "YES"])
        openDoor("Backup & Transfer")
        tap(app.text("Manage Disconnected Sources"))
        capture("settings.disconnected.no-sources", settledOn: app.text("No Sources Installed"))
    }
}

final class ScreenMapSettingsLeftBackup: ScreenMapCase {
    private func picked(_ file: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", file)).firstMatch
    }

    private func restoreWithGhost(_ hold: String) {
        launch(.populated, hold: [hold])
        openDoor("Backup & Transfer")
        tap(app.text("Restore from Backup"))
        tap(picked("demo-library"))
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Restore'")).firstMatch)
        tap(app.alerts.buttons["Wipe and Restore"])
    }

    func testReconnectGhost() {
        restoreWithGhost("backup-ghost")
        capture("settings.backup.import.restored-missing", settledOn: app.buttons["Reconnect Sources"].firstMatch)
        tap(app.buttons["Reconnect Sources"].firstMatch)
        capture("settings.backup.reconnect-lists.populated", settledOn: app.buttons["Continue"].firstMatch)
        tap(app.buttons["Continue"].firstMatch)
        capture("settings.backup.reconnect-sources.populated", settledOn: app.buttons["Close"].firstMatch)
        tap(app.buttons["Close"].firstMatch)
        capture("settings.backup.reconnect-sources.leave.confirm", settledOn: app.alerts.firstMatch)
    }

    func testReconnectEmpty() {
        restoreWithGhost("backup-ghost-installed")
        tap(app.buttons["Reconnect Sources"].firstMatch)
        capture("settings.backup.reconnect-lists.empty", settledOn: app.text("No Source Lists to Add"))
    }

    func testAutoFailure() {
        launch(.populated, fault: ["settings-backup-folder"])
        openDoor("Backup & Transfer")
        tap(app.text("Auto Backup"))
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Folder'")).firstMatch)
        capture("settings.backup.auto.failure.error", settledOn: app.alerts.firstMatch)
    }
}

final class ScreenMapSettingsLeftRules: ScreenMapCase {
    private func openSmart(_ name: String, then row: String? = nil) {
        launch(.populated, arguments: ["-AletheiaDemoSmart", "YES"])
        openDoor("Collections")
        tap(app.text(name))

        if let row { tap(app.text(row)) }
    }

    func testRebuildPopulated() {
        openSmart("Rebuild Shelf", then: "Rebuild Collection")
        capture("settings.collections.rebuild.populated", settledOn: app.buttons["Rebuild"].firstMatch)
    }

    func testRebuildEmpty() {
        openSmart("Quiet Shelf", then: "Rebuild Collection")
        capture("settings.collections.rebuild.empty", settledOn: app.text("Nothing to Rebuild"))
    }

    func testFrozen() {
        launch(.populated, arguments: ["-AletheiaDemoSmart", "YES"])
        openDoor("Collections")
        tap(labelled("CONTAINS 'stopped updating'"))
        capture("settings.collections.frozen.populated", settledOn: app.navigationBars["Filters Needing Attention"])
    }

    func testFrozenEmpty() {
        launch(.populated, hold: ["settings-collection-banner"])
        openDoor("Collections")
        tap(labelled("CONTAINS 'stopped updating'"))
        capture("settings.collections.frozen.empty", settledOn: app.text("Nothing to Fix"))
    }
}

final class ScreenMapSettingsLeftTranslations: ScreenMapCase {
    func testRemoveDetector() {
        launch(.populated, hold: ["translation-detector"])
        openDoor("Translations")
        tap(app.buttons["Remove Panel Detector"].firstMatch)
        capture("settings.translations.remove-detector.confirm", settledOn: app.alerts.firstMatch)
    }
}
