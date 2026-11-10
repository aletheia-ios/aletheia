//
//  InsightsLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    var insightsCell: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'Insights'")).firstMatch
    }

    var storySkip: XCUIElement {
        buttons["Skip"].firstMatch
    }
}
