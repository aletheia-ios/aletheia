//
//  ScreenMapLibrarySections.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapLibrarySections: ScreenMapCase {
    private func openLibrary() {
        launch(.populated)
        tap(app.tab("Library"))
        expect(app.libraryCard)
    }

    func testHeaderMenu() {
        openLibrary()
        app.sectionFold.press(forDuration: 1)
        capture("library.section-header.context-menu", settledOn: app.any("Open Random"))
    }

    func testFolded() {
        openLibrary()
        tap(app.sectionFold)
        capture("library.section.folded", settledOn: app.collapsedSection)
    }

    func testRefreshSectionAlert() {
        openLibrary()
        tap(app.refreshSection)
        capture("library.refresh-section.alert", settledOn: app.firstAlert)
        tap(app.alertCancel)
    }

    func testRefreshAllAlert() {
        openLibrary()
        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        let end = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
        capture("library.refresh-all.alert", settledOn: app.firstAlert)
        tap(app.alertCancel)
    }

    func testMarkAllReadAlert() {
        openLibrary()
        app.sectionFold.press(forDuration: 1)
        tap(app.any("Mark All as Read"))
        capture("library.mark-all-read.alert", settledOn: app.firstAlert)
        tap(app.alertCancel)
    }

    func testDeleteCollectionAlert() {
        openLibrary()
        tap(app.sectionFold)
        expect(app.collapsedSection)
        app.staticTexts["Reccs"].press(forDuration: 1)
        tap(app.any("Delete"))
        capture("library.delete-collection.alert", settledOn: app.firstAlert)
        tap(app.alertCancel)
    }

    func testSortSheet() {
        openLibrary()
        tap(app.sortPill)
        capture("library.sort.sheet", settledOn: app.sheetClose)
    }
}
