//
//  ScreenMapSearchSettings.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSearchSettings: ScreenMapCase {
    func testPopulatedAndAdultMenu() {
        launch(.populated)
        tap(app.tab("Search"))
        tap(app.buttons["gearshape"].firstMatch)
        capture("search.settings.populated", settledOn: app.switches.firstMatch)

        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Adult-Only Sources'")).firstMatch)
        capture("search.settings.adult-menu", settledOn: app.buttons["Blurred"].firstMatch)
    }

    func testRecentsEmpty() {
        launch(.populated)
        tap(app.tab("Search"))
        tap(app.buttons["Clear"].firstMatch)
        capture("search.global.recents-empty", settledOn: app.text("Your recent searches are listed here."))
    }
}
