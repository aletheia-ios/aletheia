//
//  ScreenMapSettingsBackup.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSettingsBackup: ScreenMapCase {
    func testExport() {
        launch(.populated)

openDoor("Backup & Transfer")
        capture("settings.backup.populated", settledOn: app.text("Create Backup"))

        tap(app.text("Create Backup"))
        capture("settings.backup.export.idle", settledOn: app.text("Export Library"))

        tap(app.text("Export Library"))
        capture("settings.backup.export.terms.shown", settledOn: app.navigationBars["Before You Export"])

        for term in ["Images stay here", "History follows your library", "Restoring replaces everything"] {
            tap(app.text(term))
        }

        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Export Library'"))
        let lowest = (0..<confirm.count).map { confirm.element(boundBy: $0) }.max { $0.frame.minY < $1.frame.minY }
        tap(lowest ?? confirm.firstMatch)
        expect(app.otherElements["ActivityListView"])
        tap(app.buttons["Close"].firstMatch)
        expectAbsent(app.otherElements["ActivityListView"])
        capture("settings.backup.export.ready", settledOn: app.text("Save Backup"))

        tap(app.text("Save Backup"))
        capture("settings.backup.export.share.shown", settledOn: app.otherElements["ActivityListView"])
    }

    func testImportPicker() {
        launch(.populated)

openDoor("Backup & Transfer")
        tap(app.text("Restore from Backup"))
        capture("settings.backup.import.picker.shown", settledOn: app.buttons["Cancel"].firstMatch)

        tap(app.buttons["Cancel"].firstMatch)
        capture("settings.backup.import.idle", settledOn: app.navigationBars["Restore Backup"])
    }

    func testRecent() {
        launch(.populated, arguments: ["-AletheiaDemoBackupFolder", "GONE"])

openDoor("Backup & Transfer")
        tap(app.text("Recent Backups"))
        capture("settings.backup.recent.unreachable", settledOn: app.text("Folder Unavailable"))
    }

    func testAuto() {
        let ran = ISO8601DateFormatter().string(from: Date.now.addingTimeInterval(-86_400 * 2))
        launch(
            .populated,
            arguments: [
                "-AletheiaDemoBackupFolder", "YES", "-backup.autoInterval", "weekly",
                "-backup.autoLastRun", "<date>\(ran)</date>",
            ])
        openDoor("Backup & Transfer")
        tap(app.text("Auto Backup"))
        capture("settings.backup.auto.configured", settledOn: app.text("Last Backup"))
    }
}
