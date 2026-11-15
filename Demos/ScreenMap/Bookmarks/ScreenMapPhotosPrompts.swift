//
//  ScreenMapPhotosPrompts.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapPhotosBookmark: ScreenMapCase {
    func testPreviewPrompt() {
        openReader()
        expect(app.readerPosition)

        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Save to Panels"))
        expect(app.savedBanner)

        showChrome()
        tap(app.buttons["Close"].firstMatch)
        tap(app.tab("Activity"))
        tap(app.savedPanelsRow)
        tap(app.descendants(matching: .any).matching(identifier: "panels.tile").firstMatch)
        tap(app.buttons["View panel full screen"].firstMatch)

        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Save to Photos"))

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        capture("bookmarks.preview.photos-permission", settledOn: springboard.alerts.firstMatch)
        tap(springboard.alerts.firstMatch.buttons["Don\u{2019}t Allow"].firstMatch)
    }
}

final class ScreenMapPhotosCover: ScreenMapCase {
    func testCoverPrompt() {
        launch(.populated)

        openFirstSeries()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.47)).tap()
        expect(app.navigationBars["Covers"])

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).press(forDuration: 1)
        tap(app.menuItem("Save to Photos"))

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        capture("details.covers.photos-permission", settledOn: springboard.alerts.firstMatch)
        tap(springboard.alerts.firstMatch.buttons["Don\u{2019}t Allow"].firstMatch)
    }
}
