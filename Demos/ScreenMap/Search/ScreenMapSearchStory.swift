//
//  ScreenMapSearchStory.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSearchStory: ScreenMapCase {
    func testStoryUnavailable() {
        launch(.populated)
        tap(app.tab("Search"))
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Search by Story'")).firstMatch)
        capture("search.story.unavailable", settledOn: app.text("Story Search Needs v4"))
    }

    func testPicksUnavailable() {
        launch(.populated)
        tap(app.tab("Search"))
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Picked for You'")).firstMatch)
        capture("search.picks.unavailable", settledOn: app.text("Picked for You Needs v4"))
    }
}
