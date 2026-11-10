//
//  ScreenMapStateLibrary.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapStateLibrary: ScreenMapCase {
    private static let noCollections = ["-AletheiaDemoNoCollections", "YES"]
    private static let locked = ["-AletheiaDemoLock", "YES"]

    private func openHopper() {
        tap(app.tab("Library"))
        expect(app.libraryCard)
        tap(app.hopperPicker)
        expect(app.navigationBars["Collections"])
    }

    func testHopperNoCollections() {
        launch(.populated, arguments: Self.noCollections)
        openHopper()
        capture("library.hopper.picker.no-collections", settledOn: app.buttons["New Collection"])
    }

    func testPickerAddEmpty() {
        launch(.populated, arguments: Self.noCollections)
        tap(app.tab("Library"))
        expect(app.libraryCard)
        tap(app.editButton)
        expect(app.doneButton)
        app.libraryCard.tap()
        tap(app.buttons["Collections"])
        tap(app.any("Add to Collection"))
        capture("library.collection-picker.add-empty", settledOn: app.buttons["Cancel"])
    }

    func testLockedSection() {
        launch(.populated, arguments: Self.locked)
        tap(app.tab("Library"))
        let unlock = app.buttons["Unlock"].firstMatch
        reveal(unlock)
        capture("library.section.locked", settledOn: unlock)
    }

    func testFaceIdPrompt() {
        launch(.populated, arguments: Self.locked)
        tap(app.tab("Library"))
        let unlock = app.buttons["Unlock"].firstMatch
        reveal(unlock)
        tap(unlock)
        let prompt = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        capture(
            "library.faceid.prompt",
            settledOn: prompt.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS[c] 'Face ID' OR label CONTAINS[c] 'passcode'")).firstMatch)
    }

    func testBlurred() {
        launch(.populated, arguments: Self.locked)
        tap(app.tab("Library"))
        let section = app.staticTexts["Non Boring MCs"].firstMatch
        reveal(section)
        capture("library.main.blurred", settledOn: section)
    }

    func testHomeNoContinue() {
        launch(.populated, arguments: ["-AletheiaDemoUnread", "YES"])
        tap(app.tab("Home"))
        capture("home.main.no-continue", settledOn: app.text("Continue Reading"))
    }

}
