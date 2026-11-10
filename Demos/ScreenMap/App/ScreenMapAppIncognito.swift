//
//  ScreenMapAppIncognito.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapAppIncognito: ScreenMapCase {
    override func launch() {
        app.launchArguments += ["-reader.incognitoMode", "activityOnly"]
        super.launch()
    }

    func testIncognitoBar() {
        launch(.populated)
        tap(app.tab("Library"))
        capture("app.tabs.incognito-bar", settledOn: app.buttons["Turn Off"])
    }
}
