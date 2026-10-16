//
//  TabPerf.swift
//  aletheiaPerf
//
//  Created by Angelo Carasig on 17/10/2026.
//

import XCTest

final class TabPerf: PerfCase {
    func testSearchReady() {
        measure(metrics: [interval("Search Ready")], options: windowed()) {
            launchHome()
            startMeasuring()
            tap(app.tab("Search"))
            expect(app.staticTexts["Find series across every source."])
            stopMeasuring()
        }
    }

    func testSourcesReady() {
        measure(metrics: [interval("Sources Ready")], options: windowed()) {
            launchHome()
            startMeasuring()
            tap(app.tab("Sources"))
            expect(app.element("sources.row"))
            stopMeasuring()
        }
    }

    func testActivityReady() {
        measure(metrics: [interval("Activity Ready")], options: windowed()) {
            launchHome()
            startMeasuring()
            tap(app.tab("Activity"))
            expect(app.readingActivity)
            stopMeasuring()
        }
    }

    func testSettingsOpen() {
        measure(metrics: [interval("Settings Open")], options: windowed()) {
            launchHome()
            startMeasuring()
            tap(app.navigationBars.buttons["Settings"])
            expect(app.navigationBars["Settings"])
            stopMeasuring()
        }
    }

    func testSavedPanelsOpen() {
        measure(metrics: [interval("Saved Panels Open")], options: windowed()) {
            launchHome()
            tap(app.tab("Activity"))
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Saved Panels'"))
            startMeasuring()
            tap(row.firstMatch)
            expect(app.panelsShown)
            stopMeasuring()
        }
    }
}

extension XCUIApplication {
    var readingActivity: XCUIElement {
        staticTexts.matching(
            NSPredicate(format: "label IN {'All Time', 'No Reading Activity Yet'}")
        ).firstMatch
    }

    var panelsShown: XCUIElement {
        descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'panels.tile' OR label == 'No Saved Panels Yet'")
        ).firstMatch
    }
}
