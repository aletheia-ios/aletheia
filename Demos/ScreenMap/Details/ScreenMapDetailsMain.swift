//
//  ScreenMapDetailsMain.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapDetailsMain: ScreenMapCase {
    func testPopulated() {
        launch(.populated)
        openFirstSeries()
        capture("details.main.populated", settledOn: app.moreActions)
        capture("details.continue.resume", settledOn: app.element("details.continue"))
    }

    func testExpandedText() {
        launch(.populated)
        openFirstSeries()

        tap(app.buttons["Show More"].firstMatch)
        capture("details.main.synopsis-expanded", settledOn: app.buttons["Show Less"].firstMatch)

        tapRevealed(app.buttons["Show More"].firstMatch)
        capture("details.main.tags-expanded", settledOn: app.staticTexts["Beautiful Female Lead"])
    }

    func testToolbar() {
        launch(.populated)
        openFirstSeries()

        reveal(app.element("details.stats"))
        capture("details.main.scrolled-toolbar", settledOn: app.toolbarMoreActions)

        tap(app.toolbarMoreActions)
        capture("details.actions.overflow-menu-toolbar", settledOn: app.menuItem("Edit Details"))
    }

    func testTitleMenu() {
        launch(.populated)
        openFirstSeries()
        app.seriesTitle.press(forDuration: 1)
        capture("details.header.title-menu", settledOn: app.menuItem("Copy Title"))
    }

    func testActionMenus() {
        launch(.populated)
        openFirstSeries()

        tap(app.statusAction)
        capture("details.actions.status-menu", settledOn: app.menuItem("Want to Read"))
        dismissMenu()

        tap(app.collectionsAction)
        capture("details.actions.collections-menu", settledOn: app.menuItem("New Collection"))
        dismissMenu()

        tap(app.moreActions)
        capture("details.actions.overflow-menu", settledOn: app.menuItem("Edit Details"))
    }

    func testOverflowSubmenus() {
        launch(.populated)
        openFirstSeries()

        tap(app.moreActions)
        tap(app.menuButton("Downloads"))
        capture("details.overflow.downloads-menu", settledOn: app.menuItem("Download Next"))

        tap(app.menuButton("Download Next"))
        capture("details.overflow.download-next-menu", settledOn: app.menuItem("Next Chapter"))
    }

    func testProgressMenu() {
        launch(.populated)
        openFirstSeries()

        tap(app.moreActions)
        tap(app.menuButton("Progress"))
        capture("details.overflow.progress-menu", settledOn: app.menuItem("Mark All as Read"))
    }

    func testRefreshPills() {
        launch(.populated)
        openFirstSeries()

        tap(app.moreActions)
        tap(app.menuButton("Refresh Chapters"))
        capture("details.main.refresh-pill", settledOn: app.staticTexts["Up to date"].firstMatch)
    }

    func testMetadataRefreshPill() {
        launch(.populated)
        openFirstSeries()

        tap(app.moreActions)
        tap(app.menuButton("Refresh Details"))
        capture(
            "details.main.metadata-refresh-pill",
            settledOn: app.staticTexts.matching(
                NSPredicate(format: "label IN {'Updated', 'Up to date', 'Checking'}")
            ).firstMatch)
    }

    func testRecommendationsNoModel() {
        launch(.populated)
        openFirstSeries()

        reveal(app.buttons["Choose a Model"])
        capture("details.recommendations.no-model", settledOn: app.buttons["Choose a Model"])
    }

    func testStatsPane() {
        launch(.populated)
        openFirstSeries()

        reveal(app.element("details.stats"))
        app.element("details.stats").swipeLeft()
        let locked = app.staticTexts["Keep reading"]
        capture("details.stats.history-pane", settledOn: locked)
        capture("details.stats.insights-locked", settledOn: locked)
    }
}
