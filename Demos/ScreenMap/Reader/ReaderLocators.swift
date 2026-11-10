//
//  ReaderLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    var kunonCard: XCUIElement {
        buttons.matching(NSPredicate(format: "label CONTAINS 'Kunon the Sorceror'")).firstMatch
    }

    var detailsContinue: XCUIElement {
        descendants(matching: .any)["details.continue"].firstMatch
    }

    var readerSettings: XCUIElement {
        buttons["Reader Settings"].firstMatch
    }

    var readerPosition: XCUIElement {
        staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9]+ / [0-9]+'")).firstMatch
    }

    var readerCenter: XCUICoordinate {
        coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    }

    func readerAction(_ label: String) -> XCUIElement {
        buttons[label].firstMatch
    }

    func menuItem(_ title: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", title))
            .matching(NSPredicate(format: "elementType == %d OR elementType == %d",
                XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.menuItem.rawValue))
            .firstMatch
    }
}
