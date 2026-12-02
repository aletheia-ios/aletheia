//
//  InsightsLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    var insightsCell: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'Insights'")).firstMatch
    }

    var storySkip: XCUIElement {
        buttons["Skip"].firstMatch
    }
}

extension ScreenMapCase {
    func openSeriesStats() {
        tap(app.tab("Library"))
        expect(app.libraryCard)

        let card = app.collectionViews.staticTexts["The Archmage\u{2019}s Restaurant"].firstMatch
        reveal(card)
        tap(card)
        expect(app.libraryAction)

        let stats = app.detailsStats
        reveal(stats)
        stats.swipeLeft()
    }

    func openInsightsStory() {
        openSeriesStats()
        tap(app.insightsCell)
    }
}
