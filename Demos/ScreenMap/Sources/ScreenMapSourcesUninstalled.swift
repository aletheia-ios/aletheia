//
//  ScreenMapSourcesUninstalled.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapSourcesUninstalled: ScreenMapCase {
    func testInstallSummary() {
        launch(.populated)
        tap(app.tab("Sources"))
        tap(app.sourceRow(named: "Melbourne").buttons["More"].firstMatch)
        tap(app.buttons["Remove Source"].firstMatch)
        tap(app.alerts.firstMatch.buttons["Remove"])
        expectAbsent(app.sourceRow(named: "Melbourne"))
        openInstallSheet(of: "Atsumaru")
        capture("sources.install.summary", settledOn: app.text("REQUESTS IT CAN MAKE"))
    }
}
