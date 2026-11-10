//
//  ScreenMapSourcesHome.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSourcesHome: ScreenMapCase {
    private func openHome() {
        tap(app.tab("Sources"))
        tap(app.sourceRow)
    }

    func testPopulated() {
        launch(.populated)
        tap(app.tab("Sources"))
        tap(app.sourceRow(named: "Melbourne"))
        capture("sources.home.populated", settledOn: app.card)
    }

    func testMoreMenu() {
        launch(.populated)
        openHome()
        tap(app.moreMenu)
        capture("sources.home.more-menu", settledOn: app.buttons["About & Settings"].firstMatch)
    }

    func testRevertAlert() {
        launch(.populated)
        openInstallSheet()
        tap(app.installAction)
        expectAbsent(app.navigationBars["Update Source"])
        backToSources()
        tap(app.sourceRow(named: "Melbourne"))
        tap(app.moreMenu)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Revert to'")).firstMatch)
        capture("sources.home.revert-alert", settledOn: app.alerts.firstMatch.buttons["Revert"])

        tap(app.alerts.firstMatch.buttons["Revert"])
        expectAbsent(app.alerts.firstMatch)
    }

    func testFailureAlert() {
        launch(.populated, fault: ["sources-revert"])
        openInstallSheet()
        tap(app.installAction)
        expectAbsent(app.navigationBars["Update Source"])
        backToSources()
        tap(app.sourceRow(named: "Melbourne"))
        tap(app.moreMenu)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Revert to'")).firstMatch)
        tap(app.alerts.firstMatch.buttons["Revert"])
        capture("sources.home.failure-alert", settledOn: app.alerts.firstMatch.buttons["OK"])

        tap(app.alerts.firstMatch.buttons["OK"])
        app.terminate()
        launch(.populated)
        tap(app.tab("Sources"))
        tap(app.sourceRow(named: "Melbourne"))
        tap(app.moreMenu)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Revert to'")).firstMatch)
        tap(app.alerts.firstMatch.buttons["Revert"])
        expectAbsent(app.alerts.firstMatch)
    }

    func testLocked() {
        launch(.populated, arguments: ["-AletheiaDemoLockSource", "moe.aletheia.atsumaru"])
        tap(app.tab("Sources"))
        tap(app.sourceRow(named: "Melbourne"))
        capture("sources.home.locked", settledOn: app.buttons["Unlock"].firstMatch)
    }

    func testUnlockPrompt() {
        launch(.populated, arguments: ["-AletheiaDemoLockSource", "moe.aletheia.atsumaru"])
        tap(app.tab("Sources"))
        tap(app.sourceRow(named: "Melbourne"))
        tap(app.buttons["Unlock"].firstMatch)
        let prompt = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        capture(
            "sources.home.unlock-faceid",
            settledOn: prompt.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS[c] 'Face ID' OR label CONTAINS[c] 'passcode'")).firstMatch)
    }

    func testHeroEmpty() {
        launch(.populated, fault: ["source-hero-empty"])
        tap(app.tab("Sources"))
        tap(app.sourceRow(named: "Melbourne"))
        capture("sources.home.hero-empty", settledOn: app.moreMenu)
    }

    func testPresetEmpty() {
        launch(.populated, fault: ["source-preset-empty"])
        tap(app.tab("Sources"))
        tap(app.sourceRow(named: "Melbourne"))
        capture("sources.home.preset-empty", settledOn: app.buttons["Try Again"].firstMatch)
    }

    func testNotices() {
        launch(.populated, arguments: ["-AletheiaDemoMissing", "moe.aletheia.atsumaru"])
        tap(app.tab("Sources"))
        tap(app.sourceRow(named: "Melbourne"))
        capture("sources.home.notices", settledOn: app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'left to fill in'")).firstMatch)
    }

    func testPresetFailed() {
        launch(.offline)
        openHome()
        capture("sources.home.preset-failed", settledOn: app.buttons["Try Again"].firstMatch)
    }
}
