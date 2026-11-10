//
//  ScreenMapHistoryMain.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapHistoryMain: ScreenMapCase {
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

    func testPopulated() {
        launch(.populated)
        openHistory()
        capture("history.main.populated", settledOn: app.navigationBars["Read History"])
    }
}
