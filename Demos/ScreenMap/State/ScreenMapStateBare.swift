//
//  ScreenMapStateBare.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapStateBare: ScreenMapCase {
    static let noAccounts = "anilist:absent,myanimelist:absent,mangabaka:absent"

    override func setUp() {
        super.setUp()
        XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").terminate()
    }

    func openBare(_ title: String) {
        tap(app.tab("Library"))
        expect(app.libraryCard)
        let card = app.collectionViews.staticTexts[title].firstMatch
        reveal(card)
        tap(card)
        expect(app.libraryAction)
    }

    func openUntitled() {
        tap(app.tab("Home"))
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Added '")).firstMatch
        reveal(card)
        tap(card)
        expect(app.libraryAction)
    }

    func testChecked() {
        launch(.populated, bare: true)

openBare("Checked Empty Origin")
        reveal(app.text("No Chapters"))
        capture("details.chapters.empty-none", settledOn: app.text("No Chapters"))
    }

    func testUnchecked() {
        launch(.offline, bare: true)

openBare("Unchecked Origin")
        capture("details.main.synopsis-empty", settledOn: app.text("No description available"))
        capture("details.main.cover-unavailable", settledOn: app.buttons["photo"].firstMatch)
    }

    func testFailingOrigin() {
        launch(.populated, bare: true)

openBare("Failing Origin")
        let badge = app.text("FAILING")
        reveal(badge)
        capture("details.sources.row-failing", settledOn: badge)
    }

    func testNoTitles() {
        launch(.populated, bare: true)

openUntitled()
        tap(app.seriesTitle)
        capture("details.titles.empty", settledOn: app.text("No Titles"))
    }

    func testNoCovers() {
        launch(.populated, bare: true)

openUntitled()
        tap(app.buttons["photo"].firstMatch)
        capture("details.covers.empty", settledOn: app.text("No Covers"))
    }

    func testEditEmpty() {
        launch(.populated, bare: true)

openUntitled()
        tap(app.moreActions)
        tap(app.menuButton("Edit Details"))
        capture("details.edit.empty", settledOn: app.text("No alternative titles stored"))
    }

    func testHistoryEmpty() {
        launch(.populated, bare: true)

openBare("Checked Empty Origin")
        let stats = app.detailsStats
        reveal(stats)
        stats.swipeLeft()
        tap(app.readHistoryCell)
        capture("history.main.empty", settledOn: app.navigationBars["Read History"])
    }

    func testSetupEmpty() {
        launch(.populated, trackers: Self.noAccounts, bare: true, arguments: ["-AletheiaDemoNoCollections", "YES"])

openBare("Checked Empty Origin")
        tap(app.libraryAction)
        expect(app.buttons["Add to Library"].firstMatch)
        tap(app.libraryAction)
        capture("details.setup.trackers-empty", settledOn: app.text("No Accounts Connected"))
        tap(app.staticTexts["Reading Status"].firstMatch)
        tap(app.staticTexts["Collections"].firstMatch)
        capture("details.setup.collections-empty", settledOn: app.text("No Collections Yet"))
    }

    func testTrackingEmpty() {
        launch(.populated, trackers: Self.noAccounts, bare: true)

openBare("Checked Empty Origin")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Connect'")).firstMatch
        reveal(row)
        capture("details.tracking.empty", settledOn: row)
    }
}
