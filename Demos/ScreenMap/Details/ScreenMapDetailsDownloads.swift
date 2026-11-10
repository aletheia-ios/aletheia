//
//  ScreenMapDetailsDownloads.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapDetailsDownloads: ScreenMapCase {
    private func openSeeded() {
        launch(.populated, hold: ["downloads-seed"])
        openSeries("Potion Witch")
        reveal(app.sortChapters)

        let showAll = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show All'")).firstMatch
        tapRevealed(showAll)
        expectAbsent(showAll)
    }

    private func state(_ label: String) -> XCUIElement {
        app.buttons[label].firstMatch
    }

    private func peek(_ state: XCUIElement, by dx: CGFloat) {
        let row = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: state.frame.midY))
        row.press(forDuration: 0.05, thenDragTo: row.withOffset(CGVector(dx: dx, dy: 0)))
    }

    func testRowStates() {
        openSeeded()

        reveal(state("Waiting to download, tap to cancel"))
        capture("details.chapters.row-queued", settledOn: state("Waiting to download, tap to cancel"))
        reveal(state("Downloading, tap to cancel"))
        capture("details.chapters.row-downloading", settledOn: state("Downloading, tap to cancel"))
        reveal(state("Downloaded"))
        capture("details.chapters.row-downloaded", settledOn: state("Downloaded"))
    }

    func testSwipeDelete() {
        openSeeded()
        reveal(state("Downloaded"))
        peek(state("Downloaded"), by: -140)
        capture(
            "details.chapters.swipe-trailing-delete",
            settledOn: app.buttons.matching(NSPredicate(format: "label == 'Delete Download'")).firstMatch)
    }

    func testSwipeStop() {
        openSeeded()
        reveal(state("Waiting to download, tap to cancel"))
        peek(state("Waiting to download, tap to cancel"), by: -140)
        capture(
            "details.chapters.swipe-trailing-stop",
            settledOn: app.buttons.matching(NSPredicate(format: "label == 'Stop Download'")).firstMatch)
    }

    func testAlerts() {
        launch(.populated, hold: ["downloads-seed"])
        openSeries("Potion Witch")
        reveal(app.element("details.stats"))
        tap(app.toolbarMoreActions)
        tap(app.menuButton("Downloads"))
        tap(app.menuButton("Delete Read"))
        capture("details.alert.delete-read", settledOn: app.alerts.firstMatch)
        tap(app.cancelButton)

        tap(app.toolbarMoreActions)
        tap(app.menuButton("Downloads"))
        tap(app.menuButton("Delete All"))
        capture("details.alert.delete-downloads", settledOn: app.alerts.firstMatch)
    }
}
