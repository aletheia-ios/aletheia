//
//  ScreenMapDetailsLeftovers.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapDetailsLeftovers: ScreenMapCase {
    private func openFromSearch(hold: [String] = [], fault: [String] = []) {
        launch(.populated, hold: hold, fault: fault)
        tap(app.tab("Search"))
        app.search("solo leveling")
        tap(app.card)
    }

    func testMainError() {
        openFromSearch(fault: ["details-load"])
        capture("details.main.error", settledOn: app.buttons["Try Again"].firstMatch)
    }

    func testMainErrorOffline() {
        openFromSearch(hold: ["details-load-offline"])
        capture("details.main.error-offline", settledOn: app.buttons["Try Again"].firstMatch)
    }

    func testNoSource() {
        openFromSearch(hold: ["details-no-source"])
        capture("details.main.error-no-source", settledOn: app.text("Source Unavailable"))
    }

    func testDisambiguation() {
        openFromSearch(hold: ["details-disambiguate"])
        let sheet = labelled("BEGINSWITH 'Which One' OR label BEGINSWITH 'You'")
        capture("details.disambiguation.populated", settledOn: sheet)
        tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'disambiguation.candidate'")).element(boundBy: 1))
        capture("details.disambiguation.selected", settledOn: app.buttons["disambiguation.merge"])
    }
}
