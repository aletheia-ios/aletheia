//
//  ScreenMapHistoryStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapHistoryStaged: ScreenMapCase {
    private func openHistory() {
        tap(app.tab("Library"))
        tap(app.libraryCard)
        let stats = app.detailsStats
        expect(stats)

        for _ in 0..<4 where !stats.isHittable {
            app.windows.firstMatch.swipeUp()
        }

        stats.swipeLeft()
        tap(app.readHistoryCell)
    }

    func testLoading() {
        launch(.populated, hold: ["history"])
        openHistory()
        capture("history.main.loading", settledOn: app.navigationBars["Read History"])
    }

    func testError() {
        launch(.populated, fault: ["history"])
        openHistory()
        capture("history.main.error", settledOn: app.text("Couldn't Load Read History"))
    }
}
