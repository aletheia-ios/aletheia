//
//  MatchingDemo.swift
//  aletheiaDemos
//
//  Created by Angelo Carasig on 20/9/2026.
//

import XCTest

final class MatchingDemo: DemoCase {
    func testMatching() {
        launch()

        tap(app.tab("Sources"))
        tap(app.text("Demo Fixtures"))

        step("match-states") {
            expect(app.badge("solo-ascent", .inLibrary))
            expect(app.badge("shadow-bloom", .candidates))
            expect(app.card("quiet-harbor"))
            expectAbsent(app.badge("quiet-harbor", .inLibrary))
        }

        step("duplicate-prompt") {
            tap(app.card("shadow-bloom"))
            expect(app.mergeAction)
        }

        step("merge-duplicate") {
            tap(app.candidates.element(boundBy: 0))
            tap(app.mergeAction)
            expect(app.libraryAction)
        }

        tap(app.back)

        step("add-to-library") {
            tap(app.card("quiet-harbor"))
            tap(app.libraryAction)
            tap(app.setupClose)
        }

        step("badge-follows-library") {
            tap(app.back)
            expect(app.badge("quiet-harbor", .inLibrary))
            expect(app.badge("shadow-bloom", .inLibrary))
        }
    }
}
