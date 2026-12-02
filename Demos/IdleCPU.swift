//
//  IdleCPU.swift
//  Demos
//
//  Created by Angelo Carasig on 2/12/2026.
//

import XCTest

final class IdleCPU: ScreenMapCase {
    private enum Window {
        static let idle: TimeInterval = 10
        static let settle: TimeInterval = 45
        static let story: TimeInterval = 20
        static let rest: TimeInterval = 1
        static let iterations = 5
    }

    private func idle(_ seconds: TimeInterval) {
        let pause = expectation(description: "idle")
        pause.isInverted = true
        wait(for: [pause], timeout: seconds)
    }

    private func measureIdle(_ open: () -> Void, settle: TimeInterval = Window.settle, between: () -> Void = {}) {
        open()
        idle(settle)

        let options = XCTMeasureOptions()
        options.iterationCount = Window.iterations
        options.invocationOptions = [.manuallyStart, .manuallyStop]
        measure(metrics: [XCTCPUMetric(application: app)], options: options) {
            between()
            idle(Window.rest)
            startMeasuring()
            idle(Window.idle)
            stopMeasuring()
        }
    }

    func test0SettingsRoot() {
        measureIdle {
            launch(.populated)
            openSettings()
        }
    }

    func test2InsightsSummary() {
        measureIdle {
            launch(.populated)
            openInsightsStory()
            expect(app.text("Tap to begin"))
            tap(app.storySkip)
            expect(app.buttons["Watch Again"])
        }
    }

    func test3InsightsIntroPaused() {
        measureIdle {
            launch(.populated, hold: ["insights-paused"])
            openInsightsStory()
            expect(app.text("Tap to begin"))
        }
    }

    private func wrapped(back: Bool) {
        if back {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).tap()
        }
        expect(app.text("Your week in reading"))
    }

    func test4WrappedPlaying() {
        measureIdle({
            launch(.populated, arguments: v4)
            tap(app.tab("Search"))
            expect(app.text("Your week in reading"))
        }, settle: Window.story, between: {
            wrapped(back: true)
        })
    }

    func test4ControlWrappedPaused() {
        measureIdle({
            launch(.populated, hold: ["wrapped-paused"], arguments: v4)
            tap(app.tab("Search"))
            expect(app.text("Your week in reading"))
        }, settle: Window.story, between: {
            wrapped(back: false)
        })
    }

    func test5RecommendationsDownloading() {
        measureIdle {
            launch(.populated, hold: ["recommendations-downloading"])
            openDoor("Recommendations")
            expect(app.navigationBars["Recommendations"])
        }
    }

    func test5ControlRecommendations() {
        measureIdle {
            launch(.populated)
            openDoor("Recommendations")
            expect(app.navigationBars["Recommendations"])
        }
    }

    func test6LibraryCoversLoading() {
        measureIdle {
            launch(.populated, hold: ["network"])
            tap(app.tab("Library"))
            expect(app.libraryCard)
        }
    }

    func test6ControlLibrary() {
        measureIdle {
            launch(.populated)
            tap(app.tab("Library"))
            expect(app.libraryCard)
        }
    }
}
