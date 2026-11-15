//
//  ScreenMapDetailsTracking.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapDetailsTracking: ScreenMapCase {
    private func openManage() {
        launch(.populated)

openFirstSeries()

        tapRevealed(app.buttons["tracking.anilist"].firstMatch)
        expect(app.navigationBars["AniList"])
    }

    func testManage() {
        openManage()

        capture("details.tracker-manage.populated", settledOn: app.buttons["Chapters read"].firstMatch)

        tap(app.buttons["Increase"].firstMatch)
        capture("details.tracker-manage.changed", settledOn: app.staticTexts["Unsaved changes"])
    }

    func testManageMenus() {
        openManage()

        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Status'")).firstMatch)
        capture("details.tracker-candidate.status-menu", settledOn: app.menuItem("Reading"))
        dismissMenu()

        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Score'")).firstMatch)
        capture("details.tracker-candidate.score-menu", settledOn: app.collectionViews.firstMatch)
    }

    func testManageAlerts() {
        openManage()

        tap(app.buttons["Chapters read"].firstMatch)
        capture("details.tracker-candidate.chapters-alert", settledOn: app.alerts["Chapters Read"])
        tap(app.cancelButton)
        expectAbsent(app.alerts.firstMatch)

        tap(app.buttons["Unlink from AniList"].firstMatch)
        capture("details.tracker-candidate.unlink-alert", settledOn: app.alerts.firstMatch)
        tap(app.cancelButton)
    }

    private func openCandidates() -> XCUIElement {
        launch(.populated, hold: ["details-tracker-candidates"])

openFirstSeries()

        tapRevealed(app.buttons["Link to MyAnimeList"].firstMatch)
        expect(app.navigationBars["Link to MyAnimeList"])

        return app.buttons.matching(NSPredicate(format: "label CONTAINS 'chapter'")).firstMatch
    }

    func testLink() {
        let result = openCandidates()
        capture("details.tracker-link.populated", settledOn: result)

        tap(result)
        capture("details.tracker-candidate.new", settledOn: app.text("Your Entry"))
    }

    func testLinked() {
        let result = openCandidates()
        expect(result)

        tap(result)
        expect(app.text("Your Entry"))

        let primaries = app.buttons.matching(NSPredicate(format: "label == 'Link to MyAnimeList'")).allElementsBoundByIndex
        tap(primaries.max { $0.frame.minY < $1.frame.minY } ?? app.buttons["Link to MyAnimeList"])
        capture("details.tracker-candidate.synced", settledOn: app.buttons.matching(NSPredicate(format: "label CONTAINS 'Synced'")).firstMatch)
    }

    func testLinkEmpty() {
        launch(.populated)

openFirstSeries()

        tapRevealed(app.buttons["Link to MyAnimeList"].firstMatch)
        expect(app.navigationBars["Link to MyAnimeList"])

        let field = app.searchFields.firstMatch
        tap(field)
        field.buttons["Clear text"].firstMatch.tap()
        field.typeText("zzqxjvkwq\n")
        capture("details.tracker-link.empty", settledOn: app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'no results' OR label CONTAINS[c] 'no matches'")).firstMatch)
    }

    private func saveTracker(_ step: String) {
        openManage()

        tap(app.buttons[step].firstMatch)
        tap(app.buttons["Save to AniList"].firstMatch)
        expect(app.element("Synced now"))
        tap(app.buttons["Close"].firstMatch)
    }

    private var banner: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your trackers are at'"))
            .firstMatch
    }

    func testPull() {
        saveTracker("Increase")

        capture("details.tracking.banner-pull", settledOn: banner)

        tap(banner)
        capture("details.alert.reconcile-pull", settledOn: app.alerts.firstMatch)
        tap(app.cancelButton)
    }
}
