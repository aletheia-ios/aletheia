//
//  ScreenMapStateBackup.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapStateBackup: ScreenMapCase {
    private var backupRow: XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'aletheia-auto'")).firstMatch
    }

    private func picked(_ file: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", file)).firstMatch
    }

    private func openRecent(_ folder: String) {
        launch(.populated, arguments: ["-AletheiaDemoBackupFolder", folder])
        openDoor("Backup & Transfer")
        tap(app.text("Recent Backups"))
    }

    private func openImport(_ file: String) {
        launch(.populated)
        openDoor("Backup & Transfer")
        tap(app.text("Restore from Backup"))
        tap(picked(file))
    }

    func testRecentPopulated() {
        openRecent("YES")
        capture("settings.backup.recent.populated", settledOn: backupRow)
        backupRow.swipeLeft()
        capture("settings.backup.recent.swipe.shown", settledOn: app.buttons["Delete"].firstMatch)
    }

    func testRecentDelete() {
        openRecent("YES")
        expect(backupRow)
        backupRow.swipeLeft()
        tap(app.buttons["Delete"].firstMatch)
        capture("settings.backup.recent.delete.confirm", settledOn: app.alerts.firstMatch)
    }

    func testRecentShare() {
        openRecent("YES")
        expect(backupRow)
        backupRow.swipeLeft()
        tap(app.buttons["Share"].firstMatch)
        capture("settings.backup.recent.share.shown", settledOn: app.otherElements["ActivityListView"])
    }

    func testRecentEmpty() {
        openRecent("EMPTY")
        capture("settings.backup.recent.empty", settledOn: app.navigationBars.firstMatch)
    }

    func testRecentNoFolder() {
        openRecent("NO")
        capture("settings.backup.recent.no-folder", settledOn: app.buttons["Open Auto Backup"])
    }

    func testImportError() {
        openImport("broken")
        capture("settings.backup.import.error", settledOn: app.buttons["Choose a Different File"])
    }

    func testImportReady() {
        openImport("demo-library")
        capture("settings.backup.import.ready", settledOn: app.text("Backup Found"))
    }

    func testImportWipeConfirm() {
        openImport("demo-library")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Restore'")).firstMatch)
        capture("settings.backup.import.wipe.confirm", settledOn: app.alerts.firstMatch)
    }

    func testImportRestoring() {
        launch(.populated, hold: ["settings-import-restore"])
        openDoor("Backup & Transfer")
        tap(app.text("Restore from Backup"))
        tap(picked("demo-library"))
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Restore'")).firstMatch)
        tap(app.alerts.buttons["Wipe and Restore"])
        capture("settings.backup.import.restoring", settledOn: app.text("Written So Far"))
    }

    func testImportRestored() {
        openImport("demo-library")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Restore'")).firstMatch)
        tap(app.alerts.buttons["Wipe and Restore"])
        capture("settings.backup.import.restored", settledOn: app.text("Library Restored"))
    }

    func testImportReading() {
        launch(.populated, hold: ["settings-import-read"])
        openDoor("Backup & Transfer")
        tap(app.text("Restore from Backup"))
        tap(picked("demo-library"))
        capture("settings.backup.import.reading", settledOn: app.text("Reading Backup"))
    }
}
