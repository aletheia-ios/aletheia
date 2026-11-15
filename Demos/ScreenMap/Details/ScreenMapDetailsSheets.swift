//
//  ScreenMapDetailsSheets.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapDetailsSheets: ScreenMapCase {
    override func setUp() {
        super.setUp()

        XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").terminate()
    }

    func testEdit() {
        launch(.populated)

openFirstSeries()

        tap(app.moreActions)
        tap(app.menuButton("Edit Details"))
        capture("details.edit.title", settledOn: app.navigationBars["Edit Details"])

        for (segment, id) in [
            ("Synopsis", "details.edit.synopsis"),
            ("Rating", "details.edit.rating"),
            ("Publication", "details.edit.publication"),
        ] {
            tap(app.segmentedControls.buttons[segment])
            capture(id, settledOn: app.segmentedControls.buttons[segment])
        }
    }

    func testTitles() {
        launch(.populated)

openFirstSeries()

        tap(app.seriesTitle)
        capture("details.titles.populated", settledOn: app.navigationBars["Titles"])

        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More for '")).firstMatch
        tap(more)
        capture("details.titles.row-menu", settledOn: app.menuItem("Adjust Capitalisation"))

        tap(app.menuButton("Adjust Capitalisation"))
        capture("details.titles.casing", settledOn: app.navigationBars.element(boundBy: 0).buttons.firstMatch)
    }

    func testCovers() {
        launch(.populated)

openFirstSeries()

        cover.tap()
        capture("details.covers.populated", settledOn: app.navigationBars["Covers"])

        hero.press(forDuration: 1)
        capture("details.covers.hero-context-menu", settledOn: app.menuItem("Save to Photos"))

        tap(app.menuButton("Share"))
        capture("details.covers.share-sheet", settledOn: app.otherElements["ActivityListView"].firstMatch)
    }

    func testCoverPreview() {
        launch(.populated)

openFirstSeries()

        cover.tap()
        expect(app.navigationBars["Covers"])

        hero.tap()
        capture("details.covers.preview", settledOn: app.buttons["Close"].firstMatch)

        app.images.firstMatch.press(forDuration: 1)
        capture("details.covers.preview-context-menu", settledOn: app.menuItem("Save to Photos"))
    }

    private var cover: XCUICoordinate {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.47))
    }

    private var hero: XCUICoordinate {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
    }

    func testMerge() {
        launch(.populated)

openFirstSeries()

        tap(app.moreActions)
        tap(app.menuButton("Merge Into"))
        expect(app.navigationBars["Merge Into"])
        capture("details.merge.empty", settledOn: app.searchFields.firstMatch)

        tap(app.searchFields.firstMatch)
        app.searchFields.firstMatch.typeText("Regressor")

        let candidate = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Regressor'")).firstMatch
        capture("details.merge.populated", settledOn: candidate)

        tap(candidate)
        capture("details.merge.review", settledOn: app.navigationBars["Review Merge"])

        tap(app.descendants(matching: .any)["Merge Series"].firstMatch)
        capture("details.merge.confirm-alert", settledOn: app.alerts.firstMatch)
        tap(app.cancelButton)
    }

    func testMergeSearchEmpty() {
        launch(.populated)

openFirstSeries()

        tap(app.moreActions)
        tap(app.menuButton("Merge Into"))
        expect(app.navigationBars["Merge Into"])

        let field = app.searchFields.firstMatch
        tap(field)
        field.typeText("zzqxjvkwq")
        capture("details.merge.search-empty", settledOn: app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'no ' ")).firstMatch)
    }

    func testSources() {
        launch(.populated)

openFirstSeries()

        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'PRIMARY'")).firstMatch
        reveal(row)
        tap(row)
        capture("details.sources.origin-detail", settledOn: app.navigationBars.buttons["Close"].firstMatch)

        tap(app.navigationBars.buttons["Close"].firstMatch)
        expectAbsent(app.navigationBars.buttons["Close"].firstMatch)

        tap(app.buttons.matching(NSPredicate(format: "label == 'More'")).element(boundBy: 0))
        capture("details.sources.row-menu", settledOn: app.menuItem("Set as Primary"))
    }

    func testSetup() {
        launch(.populated)

openFirstSeries()

        tap(app.libraryAction)
        expect(app.buttons["Add to Library"].firstMatch)

        tap(app.libraryAction)
        capture("details.setup.trackers", settledOn: app.setupClose)

        tap(app.staticTexts["Reading Status"].firstMatch)
        capture("details.setup.reading-status", settledOn: app.staticTexts["Want to Read"].firstMatch)

        tap(app.staticTexts["Collections"].firstMatch)
        capture("details.setup.collections", settledOn: app.buttons["New Collection"].firstMatch)
    }

    func testNotInLibrary() {
        launch(.populated)

openFirstSeries()

        tap(app.libraryAction)
        capture("details.main.not-in-library", settledOn: app.buttons["Add to Library"].firstMatch)
    }
}
