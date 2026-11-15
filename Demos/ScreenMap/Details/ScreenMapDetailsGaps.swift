//
//  ScreenMapDetailsGaps.swift
//  Demos
//
//  Created by Angelo Carasig on 10/11/2026.
//

import XCTest

final class ScreenMapDetailsGaps: ScreenMapCase {
    private func openFromSearch(_ scope: String) {
        launch(.populated, hold: [scope])

tap(app.tab("Search"))
        app.search("solo leveling")
        tap(app.card)
    }

    func testDisambiguationNoneStarted() {
        openFromSearch("details-disambiguate-none-started")
        capture("details.disambiguation.none-started", settledOn: app.navigationBars["Which One Is It?"])
    }

    func testDisambiguationSingle() {
        openFromSearch("details-disambiguate-single")
        capture("details.disambiguation.single", settledOn: app.navigationBars["You Already Have This"])
    }

    func testDisambiguationSingleStarted() {
        openFromSearch("details-disambiguate-single-started")
        capture(
            "details.disambiguation.single-started", settledOn: app.navigationBars["You're Already Reading This"])
    }

    func testNextBannerEstimating() {
        launch(.populated, hold: ["details-estimating"])

openFirstSeries()

        let banner = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chapters arrive'")).firstMatch
        tapRevealed(banner)
        expectAbsent(banner)
        capture("details.chapters.next-banner-estimating", settledOn: app.sortChapters)
    }

    func testTitleRowContextMenu() {
        launch(.populated)

openFirstSeries()
        tap(app.seriesTitle)
        expect(app.navigationBars["Titles"])

        tap(app.buttons["More for Isshiki wants to know love"].firstMatch)
        capture("details.titles.row-context-menu", settledOn: app.menuItem("Adjust Capitalisation"))
    }

    private func openUntracked(_ title: String = "Strongest Romantic", hold: String = "details-untracked") {
        launch(.populated, hold: [hold])

tap(app.tab("Library"))
        expect(app.libraryCard)
        let card = app.collectionViews.staticTexts[title].firstMatch
        reveal(card)
        tap(card)
        expect(app.libraryAction)
    }

    func testMatchFound() {
        openUntracked("Orphaned Heart", hold: "details-unclaimed")

        tap(app.libraryAction)
        tap(app.libraryAction)
        capture("details.tracking.match-found", settledOn: app.staticTexts["Match found"].firstMatch)
    }

    func testConflict() {
        openUntracked()

        tapRevealed(app.buttons["Link to MyAnimeList"].firstMatch)
        expect(app.navigationBars["Link to MyAnimeList"])
        let field = app.searchFields.firstMatch
        tap(field)
        field.buttons["Clear text"].firstMatch.tap()
        field.typeText("Strongest Romantic\n")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Strongest Romantic'")).firstMatch)
        capture(
            "details.tracker-candidate.conflict",
            settledOn: app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'is already linked to this entry'"))
                .firstMatch)
    }

    private func saveTracker(_ step: String, times: Int = 1) {
        launch(.populated)

openFirstSeries()
        tapRevealed(app.buttons["tracking.anilist"].firstMatch)
        expect(app.navigationBars["AniList"])

        for _ in 0..<times { tap(app.buttons[step].firstMatch) }

        tap(app.buttons["Save to AniList"].firstMatch)
        expect(app.element("Synced now"))
    }

    private func closeTracker() {
        tap(app.buttons["Close"].firstMatch)
    }

    private func banner(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    func testPush() {
        saveTracker("Decrease", times: 2)
        closeTracker()
        capture("details.tracking.banner-push", settledOn: banner("You're at chapter"))

        tap(banner("You're at chapter"))
        capture("details.alert.reconcile-push", settledOn: app.alerts.firstMatch)
        tap(app.cancelButton)
    }

    func testCandidateBannerPull() {
        saveTracker("Increase")
        capture("details.tracker-candidate.banner-pull", settledOn: banner("AniList is at chapter"))
    }

    func testCandidateBannerPush() {
        saveTracker("Decrease")
        capture("details.tracker-candidate.banner-push", settledOn: banner("You're at chapter"))
    }
}
