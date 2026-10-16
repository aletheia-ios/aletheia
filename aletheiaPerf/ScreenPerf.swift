//
//  ScreenPerf.swift
//  aletheiaPerf
//
//  Created by Angelo Carasig on 16/10/2026.
//

import XCTest

final class ScreenPerf: PerfCase {
    private enum Scroll {
        static let attempts = 8
    }
    func testLibraryReady() {
        measure(metrics: [interval("Library Ready")], options: windowed()) {
            launchHome()
            startMeasuring()
            openLibrary()
            stopMeasuring()
        }
    }

    func testDetailsOpen() {
        measure(metrics: [interval("Details Open")], options: windowed()) {
            launchHome()
            openLibrary()
            startMeasuring()
            tap(app.libraryCard)
            expect(app.detailsReady)
            stopMeasuring()
        }
    }

    func testReaderFirstPage() {
        measure(metrics: [interval("Reader First Page")], options: windowed()) {
            launchHome()
            openReadableSeries()
            startMeasuring()
            tap(app.continueReading)
            expect(app.loadedPage)
            stopMeasuring()
        }
    }

    func testReadHistoryOpen() throws {
        try openSeriesFromEnvironment()

        measure(metrics: [interval("Read History Open")], options: windowed()) {
            app.launch()
            expect(app.detailsReady)
            showHistoryPage()

            startMeasuring()
            tap(app.metadataCell("Read History"))
            expect(app.staticTexts["Sessions"])
            stopMeasuring()
        }
    }

    func testInsightsOpen() throws {
        try openSeriesFromEnvironment()

        measure(metrics: [interval("Insights Open")], options: windowed()) {
            app.launch()
            expect(app.detailsReady)
            showHistoryPage()

            startMeasuring()
            tap(app.metadataCell("Insights"))
            expect(app.element("insights.page"))
            stopMeasuring()
        }
    }

    private func openSeriesFromEnvironment() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let series = environment["PERF_TRACKER_SERIES"], !series.isEmpty else {
            throw XCTSkip("set PERF_TRACKER_SERIES to a series with reading history")
        }
        app.launchArguments += ["-AletheiaOpenSeries", series]
    }

    private func showHistoryPage() {
        let stats = app.scrollViews["details.stats"]
        expect(stats)
        for _ in 0..<Scroll.attempts where !stats.isHittable {
            if stats.frame.midY > app.frame.midY {
                app.swipeUp(velocity: .slow)
            } else {
                app.swipeDown(velocity: .slow)
            }
        }
        stats.swipeLeft()
        let history = app.metadataCell("Read History")
        expect(history)
        for _ in 0..<Scroll.attempts where !history.isHittable { stats.swipeLeft() }
    }

    func testTrackerSheetOpen() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let series = environment["PERF_TRACKER_SERIES"], !series.isEmpty else {
            throw XCTSkip("set PERF_TRACKER_SERIES to a series linked to a signed-in tracker")
        }
        let tracker = environment["PERF_TRACKER"] ?? "mangabaka"
        app.launchArguments += ["-AletheiaOpenSeries", series]

        measure(metrics: [interval("Tracker Sheet Open")], options: windowed()) {
            app.launch()
            expect(app.detailsReady)
            let row = app.trackerRow(tracker)
            for _ in 0..<Scroll.attempts where !row.isHittable { app.swipeUp() }

            startMeasuring()
            row.tap()
            expect(app.buttons["Close"])
            expectAbsent(app.staticTexts["Checking your list"])
            stopMeasuring()
        }
    }
}
