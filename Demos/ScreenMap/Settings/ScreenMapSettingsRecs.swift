//
//  ScreenMapSettingsRecs.swift
//  Demos
//
//  Created by Angelo Carasig on 10/11/2026.
//

import XCTest

final class ScreenMapSettingsRecs: ScreenMapCase {
    func testCellularConfirm() {
        launch(.populated, hold: ["connection-cellular"])

openDoor("Recommendations")
        tap(app.buttons["Download"].firstMatch)
        capture("settings.recommendations.cellular.confirm", settledOn: app.alerts.firstMatch)
    }

    func testRemoveConfirm() {
        launch(.populated, arguments: v4)

openDoor("Recommendations")
        tap(app.buttons["Remove v4"].firstMatch)
        capture("settings.recommendations.remove.confirm", settledOn: app.alerts["Remove v4?"])
    }
}
