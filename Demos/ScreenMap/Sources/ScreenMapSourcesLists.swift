//
//  ScreenMapSourcesLists.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSourcesLists: ScreenMapCase {
    func testPopulatedMenuAndRemove() {
        launch(.populated)
        addOfficialList()
        capture("sources.lists.populated", settledOn: app.listRow)

        app.listRow.press(forDuration: 1)
        capture("sources.lists.list-menu", settledOn: app.buttons["Remove Source List"].firstMatch)

        tap(app.buttons["Remove Source List"].firstMatch)
        capture("sources.lists.remove-alert", settledOn: app.alertCancel)
        tap(app.alertCancel)
    }

    func testListScreen() {
        launch(.populated)
        addOfficialList()
        tap(app.listRow)
        capture("sources.list.populated", settledOn: app.installGlyph)

        tap(app.refreshListButton)
        capture("sources.list.refresh-alert", settledOn: app.buttons["Check"].firstMatch)
        tap(app.alertCancel)
    }

    func testUpdateSheet() {
        launch(.populated)
        addOfficialList()
        tap(app.listRow)
        tap(app.installGlyph)
        capture("sources.install.update", settledOn: app.text("REQUESTS IT CAN MAKE"))
    }

    func testListLoading() {
        launch(.populated, hold: ["source-list"])
        addOfficialList()
        tap(app.listRow)
        capture("sources.list.loading", settledOn: app.staticTexts["Sol"])
    }

    func testInstallLoading() {
        launch(.populated, hold: ["source-install"])
        openInstallSheet()
        capture("sources.install.loading", settledOn: app.navigationBars["Install Source"])
    }

    func testInstallUnreadable() {
        launch(.populated, fault: ["source-install-stage"])
        openInstallSheet()
        capture("sources.install.failed", settledOn: app.text("Couldn't Load Source"))
    }

    func testInstallRefused() {
        launch(.populated, fault: ["source-install"])
        openInstallSheet()
        tap(app.installAction)
        capture("sources.install.install-failed", settledOn: app.text("Couldn't Install"))
    }

    func testVacatedAlert() {
        launch(.populated, arguments: ["-AletheiaDemoReplaces", "moe.aletheia.mangadex"])
        openInstallSheet(of: "Atsumaru")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'to move'")).firstMatch)
        tap(app.buttons["Select All"].firstMatch)
        tap(app.navigationBars.buttons.element(boundBy: 0))
        tap(app.installAction)
        capture("sources.install.vacated-alert", settledOn: app.alerts.firstMatch.buttons["Keep"])

        tap(app.alerts.firstMatch.buttons["Keep"])
        expectAbsent(app.alerts.firstMatch)
        backToSources()
        tap(app.sourceRow(named: "Melbourne"))
        tap(app.moreMenu)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Revert to'")).firstMatch)
        tap(app.alerts.firstMatch.buttons["Revert"])
        expectAbsent(app.alerts.firstMatch)
    }

    func testListRemoveAlert() {
        launch(.populated)
        addOfficialList()
        tap(app.listRow)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove '")).firstMatch)
        capture("sources.list.remove-alert", settledOn: app.alertCancel)
        tap(app.alertCancel)
    }

    func testListEmpty() {
        launch(.populated, fault: ["source-list-empty"])
        addOfficialList()
        tap(app.listRow)
        capture("sources.list.empty", settledOn: app.buttons["Check for Updates"].firstMatch)
    }

    func testListOutcomeAlert() {
        launch(.populated)
        addOfficialList()
        tap(app.listRow)
        tap(app.refreshListButton)
        tap(app.buttons["Check"].firstMatch)
        capture("sources.list.outcome-alert", settledOn: app.alerts.firstMatch.buttons["OK"])
    }

    func testListFailureAlert() {
        launch(.populated, fault: ["source-list-action"])
        addOfficialList()
        tap(app.listRow)
        tap(app.refreshListButton)
        tap(app.buttons["Check"].firstMatch)
        capture("sources.list.failure-alert", settledOn: app.alerts.firstMatch.buttons["OK"])
    }

    func testListsOutcomeAlert() {
        launch(.populated)
        addOfficialList()
        expect(app.listRow)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)))
        capture("sources.lists.outcome-alert", settledOn: app.alerts.firstMatch.buttons["OK"])
    }

    func testListsFailureAlert() {
        launch(.populated, fault: ["source-lists-remove"])
        addOfficialList()
        app.listRow.press(forDuration: 1)
        tap(app.buttons["Remove Source List"].firstMatch)
        tap(app.alerts.firstMatch.buttons["Remove"])
        capture("sources.lists.failure-alert", settledOn: app.alerts.firstMatch.buttons["OK"])
    }

    func testInstallElsewhere() {
        launch(.populated, arguments: ["-AletheiaDemoElsewhere", "moe.aletheia.atsumaru"])
        openInstallSheet(of: "Atsumaru")
        capture(
            "sources.install.elsewhere",
            settledOn: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Already installed from'"))
                .firstMatch)
    }

    func testInstallTakeover() {
        launch(.populated, arguments: ["-AletheiaDemoReplaces", "moe.aletheia.mangadex"])
        openInstallSheet(of: "Atsumaru")
        capture(
            "sources.install.takeover",
            settledOn: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Takes over'")).firstMatch)

        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'to move'")).firstMatch)
        capture("sources.install.candidates.populated", settledOn: app.buttons["Select All"].firstMatch)

        filterScreen("zzzz")
        capture("sources.install.candidates.no-matches", settledOn: app.noResults)
    }

    func testListNoMatches() {
        launch(.populated)
        addOfficialList()
        tap(app.listRow)
        expect(app.installGlyph)
        filterScreen("zzzz")
        capture("sources.list.no-matches", settledOn: app.noResults)
    }

    func testListsNoMatches() {
        launch(.populated)
        addOfficialList()
        filterScreen("zzzz")
        capture("sources.lists.no-matches", settledOn: app.noResults)
    }

    func testEmptyAndAddAlert() {
        launch(.populated)
        openLists()
        capture("sources.lists.empty", settledOn: app.buttons["Add a Source List"])

        tap(app.navigationBars.buttons["Add Source List"].firstMatch)
        capture("sources.lists.add-alert", settledOn: app.buttons["Continue"].firstMatch)
    }

    func testInvalidAlert() {
        launch(.populated)
        openLists()
        submitListAddress("not an address")
        capture("sources.lists.invalid-alert", settledOn: app.alertOK)
        tap(app.alertOK)
    }

    func testTrustSecure() {
        launch(.populated)
        openLists()
        submitListAddress("https://sources.aletheia.moe/main/index.json")
        capture("sources.trust.secure", settledOn: app.text("PUBLISHED BY"))
    }

    func testTrustInsecure() {
        launch(.populated)
        openLists()
        submitListAddress("http://example.com/index.json")
        capture("sources.trust.insecure", settledOn: app.text("Not sent securely"))
    }

    func testTrustFailed() {
        launch(.offline)
        openLists()
        submitListAddress("https://sources.aletheia.moe/main/index.json")
        expect(app.text("PUBLISHED BY"))
        let adds = app.buttons.matching(NSPredicate(format: "label == 'Add Source List'"))
        adds.element(boundBy: adds.count - 1).tap()
        capture("sources.trust.failed", settledOn: app.buttons["Try Again"].firstMatch)
    }
}
