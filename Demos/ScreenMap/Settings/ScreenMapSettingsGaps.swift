//
//  ScreenMapSettingsGaps.swift
//  Demos
//
//  Created by Angelo Carasig on 10/11/2026.
//

import XCTest

final class ScreenMapSettingsGapsBackup: ScreenMapCase {
    private func openAuto(folder: String? = nil) {
        launch(.populated, arguments: folder.map { ["-AletheiaDemoBackupFolder", $0] } ?? [])

openDoor("Backup & Transfer")
        tap(app.text("Auto Backup"))
    }

    func testAutoUnset() {
        openAuto(folder: "NO")
        capture("settings.backup.auto.unset", settledOn: labelled("BEGINSWITH 'Choose a folder in Files'"))
    }

    func testAutoFolderPicker() {
        openAuto(folder: "NO")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Folder'")).firstMatch)
        capture("settings.backup.auto.folder-picker.shown", settledOn: app.buttons["Cancel"].firstMatch)
    }

    func testAutoUnreachable() {
        openAuto(folder: "GONE")
        capture("settings.backup.auto.unreachable", settledOn: labelled("CONTAINS \"can't be reached\""))
    }

    private func openFound(_ file: String, fault: [String] = []) {
        launch(.populated, fault: fault)

openDoor("Backup & Transfer")
        tap(app.text("Restore from Backup"))
        tap(labelled("BEGINSWITH '\(file)'"))
    }

    func testImportDriftNewer() {
        openFound("drift-newer")
        capture("settings.backup.import.drift-newer", settledOn: labelled("CONTAINS '99.0.0'"))
    }

    func testImportDriftOlder() {
        openFound("drift-older")
        capture("settings.backup.import.drift-older", settledOn: labelled("CONTAINS '0.0.1'"))
    }

    func testImportRestoredFailures() {
        openFound("demo-library", fault: ["backup-series"])
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Restore'")).firstMatch)
        tap(app.alerts.buttons["Wipe and Restore"])
        capture("settings.backup.import.restored-failures", settledOn: app.text("Couldn't Restore"))
    }
}

final class ScreenMapSettingsGapsCollections: ScreenMapCase {
    private func openSmart(_ name: String) {
        launch(.populated, arguments: ["-AletheiaDemoSmart", "YES"])

openDoor("Collections")
        tap(app.text(name))
    }

    func testEmpty() {
        launch(.populated, arguments: ["-AletheiaDemoNoCollections", "YES"])

openDoor("Collections")
        capture("settings.collections.empty", settledOn: app.text("No Collections Yet"))
    }

    func testHiddenConfirm() {
        openSmart("Rebuild Shelf")
        expect(app.switches["Hide from Home"].firstMatch)
        app.switches["Hide from Home"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        tap(app.text("Edit Filters"))
        tap(app.buttons["Save"])
        capture("settings.collections.rules.hidden.confirm", settledOn: app.alerts.firstMatch)
    }

    func testIssues() {
        openSmart("Frozen Shelf")
        tap(app.text("Edit Filters"))
        capture("settings.collections.rules.issues", settledOn: labelled("CONTAINS 'with these filters'"))
    }

    func testValuePicker() {
        launch(.populated)

createCollection()
        tap(app.text("Weekend"))
        tap(app.text("Edit Filters"))
        tap(app.buttons["Group actions"])
        tap(app.buttons["Condition"])
        tap(app.buttons["Reading Status"].firstMatch)
        tap(app.buttons["Tag"].firstMatch)
        tap(app.buttons["Choose"].firstMatch)
        capture("settings.collections.rules.value-picker.populated", settledOn: app.navigationBars["Tag"])

        tap(app.searchFields.firstMatch)
        app.typeText("zzzzqq")
        capture("settings.collections.rules.value-picker.no-results", settledOn: labelled("BEGINSWITH 'No Results'"))
    }
}

final class ScreenMapSettingsGapsMigration: ScreenMapCase {
    private func openPicker() {
        openMoveQueue(hold: ["settings-migration-found", "settings-migration-picker"])
        searchFirstRow()
        expect(app.buttons["Save"].firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS ' chapters' AND enabled == true")).firstMatch)
        expect(app.navigationBars["Choose a Match"])
    }

    private func searchPicker(_ query: String) {
        tap(app.searchFields.firstMatch)
        tap(app.searchFields.firstMatch.buttons["Clear text"])
        app.typeText("\(query)\n")
    }

    func testPickerEmpty() {
        openPicker()
        searchPicker("emptyqq")
        capture("settings.migration.picker.empty", settledOn: app.staticTexts["No Matches"].firstMatch)
    }

    func testPickerError() {
        openPicker()
        searchPicker("failqq")
        capture("settings.migration.picker.error", settledOn: app.buttons["Try Again"].firstMatch)
    }

    func testPickerLoading() {
        openPicker()
        searchPicker("slowqq")
        capture("settings.migration.picker.loading", settledOn: app.navigationBars["Choose a Match"])
    }

    func testCovered() {
        launch(.populated, hold: ["disconnect-sibling"])

openDoor("Backup & Transfer")
        tap(app.text("Manage Disconnected Sources"))
        tap(app.scrollViews.firstMatch.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tokyo'")).firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Start'")).firstMatch)
        capture("settings.migration.queue.covered", settledOn: app.text("Already Available"))
    }

    func testNothingLeft() {
        openMoveQueue(hold: ["settings-migration-found"])
        expect(app.text("Tap to Search"))
        tap(moreMenu)
        tap(app.buttons["Search Page"].firstMatch)
        tap(app.alerts.buttons["Search Page"])
        tap(moreMenu)
        tap(app.buttons["Save Exact Matches"].firstMatch)
        tap(app.alerts.buttons["Save"])
        capture("settings.migration.queue.nothing-left", settledOn: app.text("Nothing Left"))
    }

    func testEmpty() {
        launch(.populated, hold: ["settings-tracker-empty"])

openDoor("Backup & Transfer")
        tap(app.text("From a Tracker"))
        tap(app.staticTexts["AniList"].firstMatch)
        tap(app.any("Sources"))
        pickSourceAndStart()
        capture("settings.migration.empty", settledOn: labelled("BEGINSWITH 'Nothing to '"))
    }
}

final class ScreenMapSettingsGapsTranslations: ScreenMapCase {
    func testDetectorDownloading() {
        launch(.populated, hold: ["translation-detector-downloading"])

openDoor("Translations")
        capture("settings.translations.detector-downloading", settledOn: labelled("CONTAINS ' of '"))
    }
}

final class ScreenMapSettingsGapsTracking: ScreenMapCase {
    func testWaiting() {
        launch(.populated, hold: ["tracking-waiting"], trackers: "anilist:absent")

openDoor("Tracking")
        capture("settings.tracking.waiting", settledOn: app.text("Progress is waiting to sync"))
    }
}
