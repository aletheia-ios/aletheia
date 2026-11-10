//
//  ScreenMapInsightsStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapInsightsStaged: ScreenMapCase {
    private func openStory() {
        tap(app.tab("Home"))
        tap(app.heroDetails)

        for _ in 0..<4 where !app.insightsCell.isHittable {
            app.swipeUp()
        }

        tap(app.insightsCell)
    }

    func testLoading() {
        launch(.populated, hold: ["insights"])
        openStory()
        capture("insights.story.loading", settledOn: app.buttons["Close"].firstMatch)
    }

    func testError() {
        launch(.populated, fault: ["insights"])
        openStory()
        capture("insights.story.error", settledOn: app.text("Couldn't Load Insights"))
    }
}
