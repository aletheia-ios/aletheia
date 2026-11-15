//
//  HomeLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    func onScreen(_ query: XCUIElementQuery) -> XCUIElement {
        XCTAssertTrue(query.firstMatch.waitForExistence(timeout: 20), "never appeared: \(query)")

        let screen = windows.firstMatch.frame

        return (0..<query.count).lazy.map { query.element(boundBy: $0) }
            .first { screen.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) } ?? query.firstMatch
    }

    var heroStart: XCUIElement {
        onScreen(buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Continue Chapter' OR label BEGINSWITH 'Start Chapter'")))
    }

    var heroDetails: XCUIElement {
        onScreen(buttons.matching(identifier: "info"))
    }

    var homeContent: XCUIElement {
        descendants(matching: .any)["home.content"].firstMatch
    }

    var homePanel: XCUIElement {
        descendants(matching: .any)["home.panel"].firstMatch
    }

    var seeAll: XCUIElement {
        buttons["See All"].firstMatch
    }

    var updateCard: XCUIElement {
        buttons.matching(NSPredicate(format: "label MATCHES[c] '^[0-9]+ new,.*'")).firstMatch
    }

    var markNewRead: XCUIElement {
        buttons["Mark New Chapters as Read"].firstMatch
    }

    var refreshLibrary: XCUIElement {
        buttons["Refresh Library"].firstMatch
    }
}
