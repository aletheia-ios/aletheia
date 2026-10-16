//
//  PerfCase.swift
//  aletheiaPerf
//
//  Created by Angelo Carasig on 16/10/2026.
//

import XCTest

class PerfCase: XCTestCase {
    let app = XCUIApplication()

    private enum Timing {
        static let wait: TimeInterval = 30
        static let settle: TimeInterval = 3
    }

    private enum Signpost {
        static let subsystem = "group.moe.aletheia"
        static let category = "PointsOfInterest"
    }

    static let iterations = 5

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-AletheiaFrameMonitor", "YES"]
    }

    func interval(_ name: String) -> XCTOSSignpostMetric {
        XCTOSSignpostMetric(subsystem: Signpost.subsystem, category: Signpost.category, name: name)
    }

    func windowed() -> XCTMeasureOptions {
        let options = XCTMeasureOptions()
        options.iterationCount = Self.iterations
        options.invocationOptions = [.manuallyStart, .manuallyStop]
        return options
    }

    func launchHome() {
        app.launch()
        expect(app.homeContent)
    }

    func openLibrary() {
        tap(app.tab("Library"))
        expect(app.libraryCard)
    }

    func openReadableSeries() {
        openLibrary()
        let cards = app.libraryGrid.cells.matching(identifier: "library.card")
        for index in 0..<Library.candidates {
            tap(cards.element(boundBy: index))
            expect(app.detailsReady)
            if app.continueReading.waitForExistence(timeout: Timing.settle) { return }
            app.navigationBars.buttons.element(boundBy: 0).tap()
            expect(app.libraryCard)
        }
        XCTFail("none of the first \(Library.candidates) series has a chapter to continue")
    }

    private enum Library {
        static let candidates = 6
    }

    func expect(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            element.waitForExistence(timeout: Timing.wait),
            "never appeared: \(element)", file: file, line: line)
    }

    func expectAbsent(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        XCTAssertEqual(
            XCTWaiter().wait(for: [gone], timeout: Timing.wait), .completed,
            "still present: \(element)", file: file, line: line)
    }

    func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        expect(element, file: file, line: line)
        element.tap()
    }
}

extension XCUIApplication {
    func tab(_ name: String) -> XCUIElement {
        tabBars.buttons[name].firstMatch
    }

    func element(_ identifier: String) -> XCUIElement {
        descendants(matching: .any)[identifier].firstMatch
    }

    var homeContent: XCUIElement { element("home.content") }
    var libraryGrid: XCUIElement { collectionViews["library.grid"].firstMatch }
    var libraryCard: XCUIElement { libraryGrid.cells.matching(identifier: "library.card").firstMatch }
    var detailsReady: XCUIElement { element("details.library") }
    var continueReading: XCUIElement { element("details.continue") }
    var loadedPage: XCUIElement { element("reader.page.loaded") }

    func metadataCell(_ label: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    func trackerRow(_ tracker: String) -> XCUIElement {
        element("tracking.\(tracker)")
    }
}
