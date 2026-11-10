//
//  ScreenMapAppStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapAppStaged: ScreenMapCase {
    func testLaunchLoading() {
        launch(.populated, hold: ["bootstrap"], reachesTabs: false)
        capture("app.launch.loading", settledOn: app.text("Preparing database"))
    }

    func testLaunchError() {
        launch(.populated, fault: ["bootstrap"], reachesTabs: false)
        capture("app.launch.error", settledOn: app.buttons["Try Again"])
    }
}
