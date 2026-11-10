//
//  HistoryLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    var detailsStats: XCUIElement { descendants(matching: .any)["details.stats"].firstMatch }

    var readHistoryCell: XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Read History'")).firstMatch
    }
}
