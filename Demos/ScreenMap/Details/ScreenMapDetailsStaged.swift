//
//  ScreenMapDetailsStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapDetailsStaged: ScreenMapCase {
    private enum Seed {
        static let twoSources = "The Regressor and the Blind Saintess"
    }

    private var confirm: XCUIElement {
        app.alerts.firstMatch.buttons.matching(NSPredicate(format: "label != 'Cancel'")).firstMatch
    }

    private func openOverflow(_ path: [String]) {
        reveal(app.element("details.stats"))
        tap(app.toolbarMoreActions)

        for item in path {
            tap(app.menuButton(item))
        }
    }

    private func openSourceMenu() {
        tap(app.tab("Library"))
        expect(app.libraryCard)
        let card = app.collectionViews.staticTexts[Seed.twoSources].firstMatch
        reveal(card)
        tap(card)
        expect(app.libraryAction)

        let more = app.buttons.matching(NSPredicate(format: "label == 'More'")).element(boundBy: 1)
        tapRevealed(more)
        expect(app.menuItem("Remove Source"))
    }

    func testLoading() {
        launch(.populated, hold: ["details"])
        tap(app.tab("Library"))
        tap(app.libraryCard)
        capture("details.main.loading", settledOn: app.navigationBars.firstMatch)
    }

    func testResetFailure() {
        launch(.populated, fault: ["details-reset"])
        openFirstSeries()
        openOverflow(["Reset Series"])
        tap(confirm)
        capture("details.alert.action-failure", settledOn: app.couldnt)
    }

    func testLibraryBanner() {
        launch(.populated, fault: ["details-library"])
        openFirstSeries()
        tap(app.libraryAction)
        capture("details.library.failure-banner", settledOn: app.couldnt)
    }

    func testChaptersBanner() {
        launch(.populated, fault: ["details-chapters"])
        openFirstSeries()
        openOverflow(["Progress", "Mark All as Read"])
        tap(confirm)
        capture("details.chapters.failure-banner", settledOn: app.couldnt)
    }

    func testSourcesBanner() {
        launch(.populated, fault: ["details-sources"])
        openSourceMenu()
        tap(app.menuButton("Remove Source"))
        tap(confirm)
        capture("details.sources.failure-banner", settledOn: app.couldnt)
    }

    func testTrackingBanner() {
        launch(.populated, fault: ["details-tracking"])
        openFirstSeries()
        tapRevealed(app.buttons["tracking.anilist"].firstMatch)
        expect(app.navigationBars["AniList"])
        tap(app.buttons["Unlink from AniList"].firstMatch)
        tap(app.alerts.buttons["Unlink"].firstMatch)
        capture("details.tracking.failure-banner", settledOn: app.couldnt)
    }

    func testSplitLoading() {
        launch(.populated, hold: ["details-split"])
        openSourceMenu()
        tap(app.menuButton("Split into New Series"))
        capture("details.split.loading", settledOn: app.windows.firstMatch)
    }

    func testSplitError() {
        launch(.populated, fault: ["details-split-prepare"])
        openSourceMenu()
        tap(app.menuButton("Split into New Series"))
        capture("details.split.error", settledOn: app.couldnt)
    }

    func testSplitFailureAlert() {
        launch(.populated, fault: ["details-split"])
        openSourceMenu()
        tap(app.menuButton("Split into New Series"))
        tap(app.descendants(matching: .any)["Split Series"].firstMatch)
        tap(app.alerts.buttons["Split"].firstMatch)
        capture("details.split.failure-alert", settledOn: app.couldnt)
    }

    func testMergeLoading() {
        launch(.populated, hold: ["details-merge"])
        openFirstSeries()
        tap(app.moreActions)
        tap(app.menuButton("Merge Into"))
        capture("details.merge.loading", settledOn: app.navigationBars["Merge Into"])
    }

    func testScanlatorLoading() {
        launch(.populated, hold: ["details-scanlators"])
        openFirstSeries()
        tapRevealed(app.chapterPriority)
        tap(app.menuButton("Scanlators"))
        capture("details.sources.scanlator-loading", settledOn: app.navigationBars["Scanlator Priority"])
    }

    func testLanguageLoading() {
        launch(.populated, hold: ["details-languages"])
        openFirstSeries()
        tapRevealed(app.chapterPriority)
        tap(app.menuButton("Languages"))
        capture("details.sources.language-loading", settledOn: app.navigationBars["Language Priority"])
    }

    func testTrackerLinkLoading() {
        launch(.populated, hold: ["details-tracker-link"])
        openFirstSeries()
        tapRevealed(app.buttons["Link to MyAnimeList"].firstMatch)
        capture("details.tracker-link.loading", settledOn: app.navigationBars["Link to MyAnimeList"])
    }

    func testTrackerLinkError() {
        launch(.populated, fault: ["details-tracker-link"])
        openFirstSeries()
        tapRevealed(app.buttons["Link to MyAnimeList"].firstMatch)
        capture("details.tracker-link.error", settledOn: app.couldnt)
    }

    func testTrackerCandidateLoading() {
        launch(.populated, hold: ["details-tracker-candidate"])
        openFirstSeries()
        tapRevealed(app.buttons["tracking.anilist"].firstMatch)
        capture("details.tracker-candidate.loading", settledOn: app.navigationBars["AniList"])
    }

    func testTrackerCandidateError() {
        launch(.populated, fault: ["details-tracker-candidate"])
        openFirstSeries()
        tapRevealed(app.buttons["tracking.anilist"].firstMatch)
        capture("details.tracker-candidate.error", settledOn: app.couldnt)
    }

    func testTrackerManageSaveFailed() {
        launch(.populated, fault: ["details-tracker-edit"])
        openFirstSeries()
        tapRevealed(app.buttons["tracking.anilist"].firstMatch)
        expect(app.navigationBars["AniList"])
        tap(app.buttons["Increase"].firstMatch)
        tap(app.buttons["Save to AniList"].firstMatch)
        capture("details.tracker-manage.save-failed", settledOn: app.couldnt)
    }
}
