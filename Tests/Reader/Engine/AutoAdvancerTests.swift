//
//  AutoAdvancerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
import UIKit

@testable import Aletheia

@MainActor
@Suite("AutoAdvancer")
struct AutoAdvancerTests {

    @Test(arguments: [(0.0, 1.0), (-5.0, 1.0), (4.0, 4.0), (10.0, 10.0), (60.0, 10.0)])
    func clamp(requested: TimeInterval, expected: TimeInterval) {
        let interval = AutoAdvancer.clamp(requested)

        #expect(interval == expected)
    }

    @Test
    func firesEachInterval() {
        let view = UIView()
        let advancer = AutoAdvancer(view: view, interval: 2)
        var fires = 0
        advancer.onFire = {
            fires += 1
            return true
        }
        advancer.start()
        defer { advancer.stop() }

        advancer.advance(to: 10)
        advancer.advance(to: 11)

        #expect(fires == 0)

        advancer.advance(to: 12)

        #expect(fires == 1)

        advancer.advance(to: 14)

        #expect(fires == 2)
        #expect(advancer.isRunning)
    }

    @Test
    func endsWhenFireFails() {
        let view = UIView()
        let advancer = AutoAdvancer(view: view, interval: 2)
        var ended = 0
        advancer.onFire = { false }
        advancer.onReachedEnd = { ended += 1 }
        advancer.start()
        defer { advancer.stop() }

        advancer.advance(to: 10)
        advancer.advance(to: 12)

        #expect(ended == 1)
        #expect(advancer.isRunning)
    }

    @Test
    func resetRestartsCountdown() {
        let view = UIView()
        let advancer = AutoAdvancer(view: view, interval: 2)
        var fires = 0
        var progress: [Double] = []
        advancer.onFire = {
            fires += 1
            return true
        }
        advancer.onProgress = { progress.append($0) }
        advancer.start()
        defer { advancer.stop() }

        advancer.advance(to: 10)
        advancer.advance(to: 11)
        advancer.reset()
        advancer.advance(to: 12)
        advancer.advance(to: 13)

        #expect(fires == 0)

        advancer.advance(to: 14)

        #expect(fires == 1)
        #expect(progress == [0.5, 1, 0.5, 1])
    }

    @Test
    func progressQuantised() {
        let view = UIView()
        let advancer = AutoAdvancer(view: view, interval: 10)
        var progress: [Double] = []
        advancer.onProgress = { progress.append($0) }
        advancer.start()
        defer { advancer.stop() }

        advancer.advance(to: 10)
        advancer.advance(to: 10.001)

        #expect(progress.isEmpty)

        advancer.advance(to: 10.026)
        advancer.advance(to: 10.027)

        #expect(progress == [0.995])

        advancer.advance(to: 10.1)

        #expect(progress == [0.995, 0.99])
    }
}
