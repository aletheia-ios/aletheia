//
//  SettingsLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    var settingsButton: XCUIElement {
        buttons["Settings"].firstMatch
    }

    var settingsSearch: XCUIElement {
        searchFields["Search settings"].firstMatch
    }

    func door(_ title: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    func buttonStarting(_ label: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    func exactly(_ label: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    var logRow: XCUIElement {
        let rows = buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'info, ' OR label BEGINSWITH 'debug, '"))
        return rows.element(boundBy: max(rows.count - 1, 0))
    }

    var firstCell: XCUIElement {
        cells.firstMatch
    }
}

extension ScreenMapCase {
    func openSettings() {
        tap(app.tab("Home"))
        tap(app.settingsButton)
        expect(app.door("Reader"))
    }

    func createCollection(_ name: String = "Weekend") {
        openDoor("Collections")
        addCollection(name)
    }

    func addCollection(_ name: String) {
        expect(app.buttons.matching(NSPredicate(format: "label IN {'Edit', 'Create Collection'}")).firstMatch)
        guard !app.staticTexts[name].firstMatch.exists else { return }

        tap(app.buttons["New Collection"])
        tap(app.textFields["Name"])
        app.textFields["Name"].typeText(name)
        tap(app.buttons["Create"])
        expect(app.staticTexts[name].firstMatch)
    }

    func openDoor(_ title: String) {
        openSettings()
        tap(app.door(title))
    }
}
