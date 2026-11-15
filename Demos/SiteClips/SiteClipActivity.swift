//
//  SiteClipActivity.swift
//  Demos
//
//  Created by Angelo Carasig on 12/11/2026.
//

import XCTest

final class SiteClipActivity: SiteClipCase {
    func testActivity() {
        launch(.populated)
        tap(app.tab("Activity"))
        expect(app.activityDownloads)

        step("activity") {
            let grid = app.any("Reading activity over the last 16 weeks")
            expect(grid)
            grid.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            reveal(app.sessionRow)
            pause()

            app.swipeUp()
            app.swipeUp()
            expect(app.metricButton)
            pause()

            openInsightsStory()
            expect(app.text("Tap to begin"))
            pause()

            app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
            expectAbsent(app.text("Tap to begin"))
            pause(3)

            tap(app.storySkip)
            expect(app.buttons["Watch Again"])
            pause()
        }
    }
}
