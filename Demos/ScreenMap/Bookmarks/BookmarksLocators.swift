//
//  BookmarksLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    var savedPanelsRow: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'Saved Panels, '")).firstMatch
    }
}
