//
//  ScreenMapSearchGlobal.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSearchGlobal: ScreenMapCase {
    func testResults() {
        launch(.populated)

        tap(app.tab("Search"))
        expect(app.searchField)

        app.search(app.recordedQuery)
        expectAbsent(app.text("Searching"))
        capture("search.global.results", settledOn: app.searchField)
    }

    func testSearching() {
        launch(.loading)

        tap(app.tab("Search"))
        expect(app.searchField)

        app.search(app.recordedQuery)
        capture("search.global.searching", settledOn: app.text("Searching"))
    }

    func testSectionEmpty() {
        launch(.populated)

        tap(app.tab("Search"))
        expect(app.searchField)

        app.search(app.emptyQuery)
        capture(
            "search.global.section-empty",
            settledOn: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Nothing from'")).firstMatch)
    }

    func testSectionLocked() {
        launch(.populated, arguments: ["-AletheiaDemoLockSource", "moe.aletheia.atsumaru"])

        tap(app.tab("Search"))
        expect(app.searchField)

        app.search(app.recordedQuery)

        let unlock = app.buttons["Unlock"].firstMatch
        reveal(unlock)
        capture("search.global.section-locked", settledOn: unlock)
    }

    func testUnlockPrompt() {
        launch(.populated, arguments: ["-AletheiaDemoLockSource", "moe.aletheia.atsumaru"])

        tap(app.tab("Search"))
        expect(app.searchField)

        app.search(app.recordedQuery)

        let unlock = app.buttons["Unlock"].firstMatch
        reveal(unlock)
        tap(unlock)
        expectAbsent(app.keyboards.firstMatch)

        let prompt = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        capture(
            "search.global.unlock-faceid",
            settledOn: prompt.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS[c] 'Face ID' OR label CONTAINS[c] 'passcode'")).firstMatch)
    }

    func testSettingsNoSources() {
        launch(.empty, arguments: ["-AletheiaDemoNoSources", "YES"])

        tap(app.tab("Search"))
        tap(app.buttons["gearshape"].firstMatch)
        capture("search.settings.no-sources", settledOn: app.buttons["Manage Sources"].firstMatch)
    }

    func testNoSources() {
        launch(.populated)

        tap(app.tab("Search"))
        tap(app.buttons["gearshape"].firstMatch)
        expect(app.switches.firstMatch)

        for index in 0..<app.switches.count where app.switches.element(boundBy: index).value as? String == "1" {
            app.switches.element(boundBy: index).tap()
        }

        tap(app.buttons["Close"].firstMatch)
        expect(app.searchField)

        app.search(app.recordedQuery)
        capture("search.global.no-sources", settledOn: app.text("No Sources in Search"))
    }

    func testIdleAndRecentMenu() {
        launch(.populated)

        tap(app.tab("Search"))
        capture("search.global.idle", settledOn: app.recentHeader)

        app.recentEntry.press(forDuration: 1)
        capture("search.global.recent-menu", settledOn: app.buttons["Remove"].firstMatch)
    }

    func testAdultHidden() {
        launch(.populated)

        tap(app.tab("Search"))
        expect(app.searchField)

        app.search(app.seriesQuery)
        capture(
            "search.global.adult-hidden",
            settledOn: app.buttons.matching(NSPredicate(format: "label ENDSWITH 'hidden'")).firstMatch)
    }
}
