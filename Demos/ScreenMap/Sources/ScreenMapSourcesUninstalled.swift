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

openInstallSheet(of: "Lisbon")
        capture("sources.install.summary", settledOn: app.text("REQUESTS IT CAN MAKE"))
    }
}
