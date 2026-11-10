//
//  ActivityLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    var activityDownloads: XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Downloads'")).firstMatch
    }

    var metricButton: XCUIElement {
        buttons["Metric"].firstMatch
    }

    var sessionRow: XCUIElement {
        buttons.matching(NSPredicate(format: "label CONTAINS ' finished, '")).firstMatch
    }
}
