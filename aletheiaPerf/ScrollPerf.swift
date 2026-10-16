//
//  ScrollPerf.swift
//  aletheiaPerf
//
//  Created by Angelo Carasig on 16/10/2026.
//

import XCTest

final class ScrollPerf: PerfCase {
    private enum Flings {
        static let library = 3
        static let pages = 4
    }

    func testLibraryScroll() {
        measure(
            metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric, interval("Library Scroll")],
            options: windowed()
        ) {
            launchHome()
            openLibrary()
            startMeasuring()
            for _ in 0..<Flings.library { app.libraryGrid.swipeUp(velocity: .fast) }
            stopMeasuring()
        }
    }

    func testReaderScroll() {
        measure(
            metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric, interval("Reader Scroll")],
            options: windowed()
        ) {
            launchHome()
            openReadableSeries()
            tap(app.continueReading)
            expect(app.loadedPage)
            startMeasuring()
            for _ in 0..<Flings.pages { app.swipeLeft() }
            stopMeasuring()
        }
    }
}
