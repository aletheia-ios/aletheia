//
//  Locators.swift
//  aletheiaDemos
//
//  Created by Angelo Carasig on 20/9/2026.
//

import XCTest

enum MatchBadge: String {
    case inLibrary
    case candidates
}

extension XCUIApplication {
    func tab(_ name: String) -> XCUIElement {
        tabBars.buttons[name].firstMatch
    }

    func text(_ value: String) -> XCUIElement {
        staticTexts[value].firstMatch
    }

    func card(_ slug: String) -> XCUIElement {
        descendants(matching: .any)["card.\(slug)"].firstMatch
    }

    func badge(_ slug: String, _ state: MatchBadge) -> XCUIElement {
        descendants(matching: .any)["badge.\(slug).\(state.rawValue)"].firstMatch
    }

    var libraryAction: XCUIElement {
        descendants(matching: .any)["details.library"].firstMatch
    }

    var mergeAction: XCUIElement {
        descendants(matching: .any)["disambiguation.merge"].firstMatch
    }

    var setupClose: XCUIElement {
        descendants(matching: .any)["setup.close"].firstMatch
    }

    var candidates: XCUIElementQuery {
        descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'disambiguation.candidate.'"))
    }

    var back: XCUIElement {
        navigationBars.buttons.element(boundBy: 0)
    }
}
