//
//  ScreenMapSettingsStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSettingsStaged: ScreenMapCase {
    func testLogsError() {
        launch(.populated, fault: ["logs"])
        openDoor("Logs")
        capture("settings.logs.error", settledOn: app.couldnt)
    }

    func testLogsActionFailure() {
        launch(.populated, fault: ["logs-action"])
        openDoor("Logs")
        tap(app.buttons["Log Actions"])
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Export'")).firstMatch)
        capture("settings.logs.failure.error", settledOn: app.couldnt)
    }

    func testBackupExportError() {
        launch(.populated, fault: ["settings-backup-export"])
        openDoor("Backup & Transfer")
        tap(app.text("Create Backup"))
        tap(app.text("Export Library"))
        for term in ["Images stay here", "History follows your library", "Restoring replaces everything"] {
            tap(app.text(term))
        }
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Export Library'"))
        let lowest = (0..<confirm.count).map { confirm.element(boundBy: $0) }.max { $0.frame.minY < $1.frame.minY }
        tap(lowest ?? confirm.firstMatch)
        capture("settings.backup.export.error", settledOn: app.couldnt)
    }

    func testRecentBackupsLoading() {
        launch(.populated, hold: ["settings-recent-backups"])
        openDoor("Backup & Transfer")
        tap(app.text("Recent Backups"))
        capture("settings.backup.recent.loading", settledOn: app.navigationBars.firstMatch)
    }

    func testTranslationsLoading() {
        launch(.populated, hold: ["settings-translations"])
        openDoor("Translations")
        capture("settings.translations.loading", settledOn: app.navigationBars.firstMatch)
    }

    func testMigrationLoading() {
        launch(.populated, hold: ["settings-migration"])
        openDoor("Backup & Transfer")
        tap(app.text("Move Series"))
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS ' Series, ' AND enabled == true")).firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'How to Move'")).firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sources'")).firstMatch)
        capture("settings.move.to.loading", settledOn: app.navigationBars.firstMatch)
    }

    func testCollectionRebuildLoading() {
        launch(.populated, hold: ["settings-collection-rebuild"])
        createCollection()
        tap(app.text("Weekend"))
        tap(app.text("Edit Filters"))
        capture("settings.collections.rebuild.loading", settledOn: app.navigationBars.firstMatch)
    }

    func testCollectionMembersLoading() {
        launch(.populated, hold: ["settings-collection-members"])
        createCollection()
        tap(app.text("Weekend"))
        tap(app.text("Series"))
        capture("settings.collections.members.loading", settledOn: app.navigationBars.firstMatch)
    }
}
