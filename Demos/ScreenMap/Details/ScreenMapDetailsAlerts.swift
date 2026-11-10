//
//  ScreenMapDetailsAlerts.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapDetailsAlerts: ScreenMapCase {
    private func overflowAlert(_ id: String, path: [String], dismiss: String = "Cancel") {
        tap(app.toolbarMoreActions)

        for item in path {
            tap(app.menuButton(item))
        }

        capture(id, settledOn: app.alerts.firstMatch)
        tap(app.alerts.buttons[dismiss].firstMatch)
        expectAbsent(app.alerts.firstMatch)
    }

    func testOverflowAlerts() {
        launch(.populated)
        openFirstSeries()
        reveal(app.element("details.stats"))

        overflowAlert("details.alert.reset-series", path: ["Reset Series"])
        overflowAlert("details.alert.mark-read", path: ["Progress", "Mark All as Read"])
        overflowAlert("details.alert.mark-unread", path: ["Progress", "Mark All as Unread"])
        overflowAlert("details.alert.download-unread", path: ["Downloads", "Download Unread"])
        overflowAlert("details.alert.download-all", path: ["Downloads", "Download All"])
        overflowAlert("details.alert.nothing-to-delete", path: ["Downloads", "Delete All"], dismiss: "OK")
    }
}
