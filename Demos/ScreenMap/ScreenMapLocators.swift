//
//  ScreenMapLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 6/11/2026.
//

import XCTest

extension XCUIApplication {
    var libraryCard: XCUIElement {
        descendants(matching: .any)["library.card"].firstMatch
    }

    var sortPill: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sort '")).firstMatch
    }

    var seriesMenuItem: XCUIElement {
        descendants(matching: .any)["Refresh Chapters"].firstMatch
    }

    var sheetClose: XCUIElement {
        buttons["Close"].firstMatch
    }

    var couldnt: XCUIElement {
        staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Couldn")).firstMatch
    }
}
