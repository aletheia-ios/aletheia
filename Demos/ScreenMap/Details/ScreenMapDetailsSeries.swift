//
//  ScreenMapDetailsSeries.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapDetailsSeries: ScreenMapCase {
    private enum Seed {
        static let caughtUp = "Surviving the Romance Fantasy"
        static let unstarted = "Kaiju Girl Caramelise"
        static let noChapters = "The Apothecary Diaries"
        static let twoSources = "The Regressor and the Blind Saintess"
    }

    func testCaughtUp() {
        launch(.populated)
        openSeries(Seed.caughtUp)
        capture("details.continue.caught-up", settledOn: app.staticTexts["All Caught Up"])
    }

    func testStart() {
        launch(.populated)
        openSeries(Seed.unstarted)
        capture("details.continue.start", settledOn: app.element("details.continue"))
    }

    func testNoChapters() {
        launch(.populated)
        openSeries(Seed.noChapters)

        reveal(app.chapterFilters)
        capture("details.chapters.skeleton", settledOn: app.chapterFilters)
    }

    func testEmptyPriorities() {
        launch(.populated)
        openSeries(Seed.noChapters)

        tapRevealed(app.chapterPriority)
        tap(app.menuButton("Scanlators"))
        capture("details.sources.scanlator-empty", settledOn: app.navigationBars["Scanlator Priority"])
        tap(app.buttons["Cancel"].firstMatch)
        expectAbsent(app.navigationBars["Scanlator Priority"])

        tap(app.chapterPriority)
        tap(app.menuButton("Languages"))
        capture("details.sources.language-empty", settledOn: app.navigationBars["Language Priority"])
    }

    func testAllRead() {
        launch(.populated)
        openSeries(Seed.caughtUp)

        tapRevealed(app.chapterFilters)
        expect(app.navigationBars["Filters"])
        tap(filterRow("Unread"))
        tap(app.buttons["Apply"].firstMatch)
        capture("details.chapters.all-read", settledOn: app.buttons["Show Read Chapters"])
    }

    func testNoMatches() {
        launch(.populated)
        openSeries(Seed.unstarted)

        tapRevealed(app.chapterFilters)
        expect(app.navigationBars["Filters"])
        app.navigationBars["Filters"].swipeUp()
        tapRevealed(filterRow("Downloaded"))
        tap(app.buttons["Apply"].firstMatch)
        capture("details.chapters.no-matches", settledOn: app.buttons["Clear Filters"])
    }

    private func filterRow(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, "\(title),")).firstMatch
    }

    private func openSourceMenu() {
        launch(.populated)
        openSeries(Seed.twoSources)

        let more = app.buttons.matching(NSPredicate(format: "label == 'More'")).element(boundBy: 1)
        tapRevealed(more)
        expect(app.menuItem("Remove Source"))
    }

    func testRemoveSource() {
        openSourceMenu()
        tap(app.menuButton("Remove Source"))
        capture("details.alert.remove-source", settledOn: app.alerts.firstMatch)
        tap(app.cancelButton)
    }

    func testSourceOrder() {
        openSourceMenu()
        tap(app.menuButton("Change Priority"))
        capture("details.sources.order", settledOn: app.navigationBars["Source Priority"])
    }

    func testSplit() {
        openSourceMenu()
        tap(app.menuButton("Split into New Series"))
        let split = app.descendants(matching: .any)["Split Series"].firstMatch
        capture("details.split.review", settledOn: split)

        tap(split)
        capture("details.split.confirm-alert", settledOn: app.alerts.firstMatch)
        tap(app.cancelButton)
    }
}

extension ScreenMapCase {
    func openSeries(_ title: String) {
        tap(app.tab("Library"))
        expect(app.libraryCard)
        let card = app.collectionViews.staticTexts[title].firstMatch
        reveal(card)
        tap(card)
        expect(app.libraryAction)
    }
}
