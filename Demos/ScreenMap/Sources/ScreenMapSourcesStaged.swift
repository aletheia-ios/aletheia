//
//  ScreenMapSourcesStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSourcesStaged: ScreenMapCase {
    private var confirm: XCUIElement {
        app.alerts.firstMatch.buttons.matching(NSPredicate(format: "label != 'Cancel'")).firstMatch
    }

    func testMainFailureAlert() {
        launch(.populated, fault: ["sources-remove"])
        tap(app.tab("Sources"))
        tap(app.sourceRowMore)
        tap(app.buttons["Remove Source"].firstMatch)
        tap(confirm)
        capture("sources.main.failure-alert", settledOn: app.couldnt)
    }

    func testHomeLoading() {
        launch(.populated, hold: ["source-home"])
        tap(app.tab("Sources"))
        tap(app.sourceRow)
        capture("sources.home.loading", settledOn: app.moreMenu)
    }
}
