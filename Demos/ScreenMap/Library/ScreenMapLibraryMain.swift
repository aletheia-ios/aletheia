//
//  ScreenMapLibraryMain.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapLibraryMain: ScreenMapCase {
    private func openLibrary(_ mode: ScreenMapMode = .populated) {
        launch(mode)

        tap(app.tab("Library"))
        expect(app.libraryCard)
    }

    private func startSelecting() {
        tap(app.editButton)
        expect(app.doneButton)

        app.libraryCard.tap()
    }

    func testPopulated() {
        openLibrary()

        capture("library.main.populated", settledOn: app.libraryCard)
        capture("app.tabs.bar", settledOn: app.tabBars.firstMatch)
    }

    func testSelecting() {
        openLibrary()

        tap(app.editButton)
        capture("library.main.selecting", settledOn: app.doneButton)
    }

    func testSelectionMenus() {
        openLibrary()
        startSelecting()

        tap(app.buttons["Collections"])
        capture("library.selection.collections-menu", settledOn: app.any("Add to Collection"))
    }

    func testRefreshMenu() {
        openLibrary()
        startSelecting()

        tap(app.buttons["Refresh"])
        capture("library.selection.refresh-menu", settledOn: app.any("Refresh Details"))
    }

    func testReadStateMenu() {
        openLibrary()
        startSelecting()

        tap(app.buttons["Read State"])
        capture("library.selection.read-state-menu", settledOn: app.any("Mark as Unread"))
    }

    func testMarkReadAlert() {
        openLibrary()
        startSelecting()

        tap(app.buttons["Read State"])
        tap(app.any("Mark as Read"))
        capture("library.confirm-mark-read.alert", settledOn: app.firstAlert)
        tap(app.alertCancel)
    }

    func testMarkUnreadAlert() {
        openLibrary()
        startSelecting()

        tap(app.buttons["Read State"])
        tap(app.any("Mark as Unread"))
        capture("library.confirm-mark-unread.alert", settledOn: app.firstAlert)
        tap(app.alertCancel)
    }

    func testRemoveAlert() {
        openLibrary()
        startSelecting()

        tap(app.buttons["Remove from Library"])
        capture("library.confirm-remove.alert", settledOn: app.firstAlert)
        tap(app.alertCancel)
    }

    func testCardContextMenu() {
        openLibrary()

        app.libraryCard.press(forDuration: 1)
        capture("library.card.context-menu", settledOn: app.seriesMenuItem)
    }

    func testSearching() {
        openLibrary()

        tap(app.searchFields.firstMatch)
        app.searchFields.firstMatch.typeText("the")

        let handoff = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Search every source'")).firstMatch
        expect(handoff)

        app.libraryCard.swipeDown()
        XCTAssertGreaterThan(handoff.frame.minY, app.searchFields.firstMatch.frame.maxY)
        capture("library.main.searching", settledOn: handoff)
    }

    func testEmptyFiltered() {
        openLibrary()

        tap(app.searchFields.firstMatch)
        app.searchFields.firstMatch.typeText("zzqxj")
        capture("library.main.empty-filtered", settledOn: app.buttons["Clear Filters"])
    }
}
