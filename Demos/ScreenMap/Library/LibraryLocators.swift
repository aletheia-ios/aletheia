//
//  LibraryLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    func any(_ label: String) -> XCUIElement {
        descendants(matching: .any)[label].firstMatch
    }

    var editButton: XCUIElement { buttons["Edit"].firstMatch }

    var doneButton: XCUIElement { buttons["Done"].firstMatch }

    var filterButton: XCUIElement { buttons["Library filters"].firstMatch }

    var hopperPicker: XCUIElement { buttons["Jump to Collection"].firstMatch }

    func filterTab(_ title: String) -> XCUIElement { buttons[title].firstMatch }

    var firstChip: XCUIElement {
        buttons.matching(NSPredicate(format: "value == 'Any'")).firstMatch
    }

    var showAll: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show All'")).firstMatch
    }

    var sectionFold: XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "value == 'Expanded'")).firstMatch
    }

    var collapsedSection: XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "value == 'Collapsed'")).firstMatch
    }

    var refreshSection: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'Refresh ' AND label != 'Refresh'")).firstMatch
    }

    var firstAlert: XCUIElement { alerts.firstMatch }
}
