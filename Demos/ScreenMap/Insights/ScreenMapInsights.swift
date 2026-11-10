//
//  ScreenMapInsights.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapInsights: ScreenMapCase {
    func testStory() {
        launch(.populated)
        tap(app.tab("Home"))
        tap(app.heroDetails)

        for _ in 0..<4 where !app.insightsCell.isHittable {
            app.swipeUp()
        }

        tap(app.insightsCell)
        capture("insights.story.intro", settledOn: app.text("Tap to begin"))

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        expectAbsent(app.text("Tap to begin"))
        capture("insights.story.insight", settledOn: app.storySkip)

        tap(app.storySkip)
        capture("insights.story.summary", settledOn: app.buttons["Watch Again"])
    }
}
