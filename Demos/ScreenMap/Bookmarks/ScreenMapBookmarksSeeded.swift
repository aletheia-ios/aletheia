//
//  ScreenMapBookmarksSeeded.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapBookmarksSeeded: ScreenMapCase {
    private var tiles: XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "panels.tile")
    }

    private func openList(hold: [String] = []) {
        launch(.populated, hold: ["bookmarks-seed"] + hold)

        tap(app.tab("Activity"))
        tap(app.savedPanelsRow)
        expect(tiles.firstMatch)
    }

    private func openTile(_ index: Int) {
        openList()

        tap(tiles.element(boundBy: index))
    }

    func testBlurred() {
        openList(hold: ["bookmarks-blurred"])

        capture("bookmarks.list.blurred", settledOn: tiles.firstMatch)
    }

    func testSeriesScoped() {
        launch(.populated, hold: ["bookmarks-seed"])

        openSeries("Potion Witch")
        tapRevealed(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Saved Panels'")).firstMatch)
        expect(tiles.firstMatch)
        capture("bookmarks.list.series-scoped", settledOn: tiles.firstMatch)
    }

    func testDeleteAlert() {
        openTile(0)

        tap(app.buttons["Delete Panel"].firstMatch)
        capture("bookmarks.detail.delete.alert", settledOn: app.alerts.firstMatch)
    }

    func testShare() {
        openTile(0)

        tap(app.buttons["Share"].firstMatch)
        capture("bookmarks.share.sheet", settledOn: app.otherElements["ActivityListView"])
    }

    func testImageUnavailable() {
        openTile(1)

        capture("bookmarks.detail.image-unavailable", settledOn: app.text("Image Unavailable"))
    }

    func testSeriesUnavailable() {
        openTile(4)

        reveal(app.text("Series Unavailable"))
        capture("bookmarks.detail.series-unavailable", settledOn: app.text("Series Unavailable"))
    }

    func testChapterUnavailable() {
        openTile(2)

        reveal(labelled("CONTAINS 'Chapter Unavailable'"))
        capture("bookmarks.detail.chapter-unavailable", settledOn: labelled("CONTAINS 'Chapter Unavailable'"))
    }
}
