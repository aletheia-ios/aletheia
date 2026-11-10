//
//  SearchLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    var searchField: XCUIElement {
        searchFields.firstMatch
    }

    var recentHeader: XCUIElement {
        text("Recent")
    }

    var seriesQuery: String {
        "solo leveling"
    }

    var emptyQuery: String {
        "xqzvw"
    }

    var recordedQuery: String {
        "witch"
    }

    var unrecordedQuery: String {
        "qkzjx"
    }

    var recentEntry: XCUIElement {
        buttons[seriesQuery].firstMatch
    }

    var refineButton: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'Refine'")).firstMatch
    }

    var sortButton: XCUIElement {
        buttons.containing(.image, identifier: "arrow.up.arrow.down").firstMatch
    }

    var card: XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'card.'")).firstMatch
    }

    func search(_ query: String) {
        searchField.tap()
        searchField.typeText("\(query)\n")
    }
}
