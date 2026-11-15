//
//  ScreenMapInsightsStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapInsightsStaged: ScreenMapCase {
    private func openStory() {
        openInsightsStory()
    }

    func testLoading() {
        launch(.populated, hold: ["insights"])

openStory()

        capture("insights.story.loading", settledOn: app.buttons["Close"].firstMatch)
    }

    func testPaused() {
        launch(.populated, hold: ["insights-paused"])

openStory()
        expect(app.text("Tap to begin"))

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        expectAbsent(app.text("Tap to begin"))
        capture("insights.story.paused", settledOn: app.storySkip)
    }

    func testError() {
        launch(.populated, fault: ["insights"])

openStory()

        capture("insights.story.error", settledOn: app.text("Couldn't Load Insights"))
    }
}
