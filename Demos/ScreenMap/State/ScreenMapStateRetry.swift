//
//  ScreenMapStateRetry.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapStateRetry: ScreenMapCase {
    private func saveAndOpenPanels() {
        openReader()
        expect(app.readerPosition)
        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Save to Panels"))
        expect(app.text("Saved to Panels"))
        showChrome()
        tap(app.buttons.matching(NSPredicate(format: "label IN {'Close','Done','Back','Exit'}")).firstMatch)
        tap(app.tab("Activity"))
        tap(app.savedPanelsRow)
    }

    func testSourcesEmpty() {
        launch(.empty, arguments: ["-AletheiaDemoNoSources", "YES"])
        openDoor("Manage Sources")
        capture("settings.sources.empty", settledOn: app.text("No Sources Yet"))
    }

    func testTranslationsNone() {
        launch(.populated, fault: ["settings-translations-empty"])
        openDoor("Translations")
        capture("settings.translations.no-languages", settledOn: app.text("None are available on this device."))
    }

    func testEmptySection() {
        launch(.populated, arguments: ["-AletheiaDemoEmptyCollection", "YES"])
        tap(app.tab("Library"))
        let shelf = app.staticTexts["Empty Shelf"].firstMatch
        reveal(shelf)
        capture("library.section.empty", settledOn: shelf)
    }

    func testDeleteLocked() {
        launch(.populated, arguments: ["-AletheiaDemoLock", "YES"])
        tap(app.tab("Library"))
        expect(app.libraryCard)
        tap(app.hopperPicker)
        expect(app.navigationBars["Collections"])
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.765)).press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.765)))
        tap(app.buttons["Delete"].firstMatch)
        capture("library.delete-collection-locked.alert", settledOn: app.alerts.firstMatch)
    }

    func testBookmarksSortMenu() {
        saveAndOpenPanels()
        tap(app.navigationBars.buttons.element(boundBy: 1))
        capture(
            "bookmarks.list.sort-menu",
            settledOn: app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS[c] 'newest' OR label CONTAINS[c] 'oldest' OR label CONTAINS[c] 'date'")
            ).firstMatch)
    }

    func testPreview() {
        saveAndOpenPanels()
        tap(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Kunon'")).firstMatch)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
        capture("bookmarks.preview.populated", settledOn: app.sheetClose)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1)
        capture("bookmarks.preview.menu", settledOn: app.menuItem("Save to Photos"))
    }
}

final class ScreenMapStateRestoreFlow: ScreenMapCase {
    func testTrackerRestore() {
        launch(.populated)
        openDoor("Backup & Transfer")
        tap(app.text("From a Tracker"))
        capture("settings.tracker-restore.tracker.populated", settledOn: app.staticTexts["AniList"].firstMatch)
        tap(app.staticTexts["AniList"].firstMatch)
        tap(app.any("Sources"))
        capture("settings.tracker-restore.sources.populated", settledOn: app.navigationBars.firstMatch)
    }
}
