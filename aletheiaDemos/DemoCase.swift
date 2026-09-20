//
//  DemoCase.swift
//  aletheiaDemos
//
//  Created by Angelo Carasig on 20/9/2026.
//

import XCTest

class DemoCase: XCTestCase {
    let app = XCUIApplication()

    private enum Timing {
        static let wait: TimeInterval = 20
        static let dwell: TimeInterval = 1.2
    }

    override func setUp() {
        continueAfterFailure = false
    }

    func launch() {
        app.launch()
    }

    func step(_ slug: String, _ body: () throws -> Void) rethrows {
        try XCTContext.runActivity(named: slug) { _ in
            print("DEMO-CLIP \(slug) start \(Date().timeIntervalSince1970)")
            try body()
            Thread.sleep(forTimeInterval: Timing.dwell)
            print("DEMO-CLIP \(slug) end \(Date().timeIntervalSince1970)")
        }
    }

    func expect(
        _ element: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(
            element.waitForExistence(timeout: Timing.wait),
            "never appeared: \(element)", file: file, line: line)
    }

    func expectAbsent(
        _ element: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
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
