//
//  ScreenMapHome.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapHome: ScreenMapCase {
    func testPopulated() {
        launch(.populated)

        tap(app.tab("Home"))
        capture("home.main.populated", settledOn: app.heroStart)
    }

    func testEmpty() {
        launch(.empty)

        tap(app.tab("Home"))
        capture("home.main.empty", settledOn: app.buttons["Browse Sources"])
    }

    func testLoading() {
        launch(.loading)

        tap(app.tab("Home"))
        capture("home.main.loading", settledOn: app.navigationBars["Home"])
    }

    func testUpdateCardMenu() {
        launch(.populated)

        tap(app.tab("Home"))
        expect(app.updateCard)

        app.updateCard.press(forDuration: 1)
        capture("home.update-card.context-menu", settledOn: app.markNewRead)
    }

    func testPanelMenuAndDelete() {
        openReader()
        expect(app.readerPosition)

        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Save to Panels"))
        expect(app.text("Saved to Panels"))

        showChrome()
        tap(app.sheetClose)
        tap(app.back)
        tap(app.tab("Home"))
        expect(app.homeContent)

        for _ in 0..<4 where !app.homePanel.isHittable {
            app.homeContent.swipeUp()
        }

        app.homePanel.press(forDuration: 1)
        capture("home.panel.context-menu", settledOn: app.buttons["Delete"])

        tap(app.buttons["Delete"])
        capture("home.panel-delete.confirm", settledOn: app.alerts["Delete Panel?"])
        tap(app.alerts.buttons["Cancel"])
    }
}

final class ScreenMapHomeUpdates: ScreenMapCase {
    private func openUpdates() {
        launch(.populated)

        tap(app.tab("Home"))
        expect(app.homeContent)

        tap(app.seeAll)
        expect(app.navigationBars["New Chapters"])
    }

    func testPopulatedAndMenu() {
        openUpdates()

        capture("home.updates.populated", settledOn: app.text("All Updates"))

        app.updateCard.press(forDuration: 1)
        capture("home.updates.context-menu", settledOn: app.markNewRead)
    }

    func testChartDays() {
        openUpdates()
        expect(app.text("All Updates"))

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.89, dy: 0.42)).tap()
        expectAbsent(app.text("All Updates"))
        capture("home.updates.day-selected", settledOn: app.text("Update Activity"))

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.14, dy: 0.42)).tap()
        capture("home.updates.day-empty", settledOn: app.text("No series updated on this day."))
    }

    func testRefresh() {
        openUpdates()

        tap(app.refreshLibrary)
        capture("home.refresh-confirm.shown", settledOn: app.alerts["Refresh Library?"])
        tap(app.alerts.buttons["Cancel"])
    }
}
