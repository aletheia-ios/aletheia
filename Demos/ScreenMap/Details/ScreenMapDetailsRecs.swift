//
//  ScreenMapDetailsRecs.swift
//  Demos
//
//  Created by Angelo Carasig on 10/11/2026.
//

import XCTest

final class ScreenMapDetailsRecs: ScreenMapCase {
    private func openRecommendations(hold: [String] = [], fault: [String] = []) {
        launch(.populated, hold: hold, fault: fault, arguments: v4)

openFirstSeries()
        reveal(app.staticTexts["Recommendations"].firstMatch)
    }

    func testPopulated() {
        openRecommendations()
        capture("details.recommendations.populated", settledOn: app.text("Similar Titles"))
    }

    func testLoading() {
        openRecommendations(hold: ["details-recs"])
        capture("details.recommendations.loading", settledOn: app.text("Finding Recommendations"))
    }

    func testEmpty() {
        openRecommendations(hold: ["details-recs-empty"])
        capture("details.recommendations.empty", settledOn: app.text("No Similar Titles"))
    }

    func testFailed() {
        openRecommendations(fault: ["details-recs"])
        capture("details.recommendations.failed", settledOn: app.text("Couldn't Load Recommendations"))
    }
}
