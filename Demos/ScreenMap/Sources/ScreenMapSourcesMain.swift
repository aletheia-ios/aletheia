//
//  ScreenMapSourcesMain.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSourcesMain: ScreenMapCase {
    func testPopulatedMenuAndRemove() {
        launch(.populated)
        tap(app.tab("Sources"))
        capture("sources.main.populated", settledOn: app.sourceRow)

        tap(app.sourceRowMore)
        capture("sources.row.menu.installed", settledOn: app.buttons["Remove Source"].firstMatch)

        tap(app.buttons["Remove Source"].firstMatch)
        capture("sources.main.remove-alert", settledOn: app.alertCancel)
        tap(app.alertCancel)
    }

    func testSearching() {
        launch(.populated)
        tap(app.tab("Sources"))
        expect(app.sourceRow)
        tap(app.textFields.firstMatch)
        app.textFields.firstMatch.typeText("ber")
        capture(
            "sources.main.searching",
            settledOn: app.descendants(matching: .any).matching(
                NSPredicate(format: "label BEGINSWITH 'Search every source'")
            ).firstMatch)
    }

    func testLoading() {
        launch(.loading)
        tap(app.tab("Sources"))
        capture("sources.main.loading", settledOn: app.navigationBars["Sources"])
    }

    func testDisconnectedExpanded() {
        launch(.empty, arguments: ["-AletheiaDemoNoSources", "YES"])
        tap(app.tab("Sources"))
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Disconnected'")).firstMatch)
        capture("sources.main.expanded", settledOn: app.sourceRow)

        tap(app.sourceRowMore)
        capture("sources.row.menu.disconnected", settledOn: app.buttons["Browse Source Lists"].firstMatch)
    }

    func testEmptyNoLists() {
        launch(.populated, arguments: ["-AletheiaDemoHide", "sources"])
        tap(app.tab("Sources"))
        capture("sources.main.empty-no-lists", settledOn: app.buttons["Add a Source List"].firstMatch)
    }

    func testNotices() {
        launch(.populated, hold: ["connection-vpn", "connection-cellular"])
        tap(app.tab("Sources"))
        capture(
            "sources.main.notices",
            settledOn: app.staticTexts.matching(NSPredicate(format: "label == 'VPN connected'")).firstMatch)
    }

    func testEmptyWithLists() {
        launch(.populated, arguments: ["-AletheiaDemoHide", "sources"])
        addOfficialList()
        backToSources()
        capture("sources.main.empty-with-lists", settledOn: app.buttons["Browse Source Lists"].firstMatch)
    }

    func testUpdateAlert() {
        launch(.populated)
        addOfficialList()
        backToSources()
        tap(app.updateAllButton)
        capture("sources.main.update-alert", settledOn: app.alerts.firstMatch.buttons["Update"])
    }
}
