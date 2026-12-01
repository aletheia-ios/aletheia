//
//  SourceHeroMotionTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import Foundation
import Testing
@testable import Aletheia

@Suite("SourceHero motion")
struct SourceHeroMotionTests {

    private let start = Date(timeIntervalSinceReferenceDate: 1000)

    @Test func seamlessLoop() {
        for cycle in [5.0, 15.0, 60.0] {
            for loop in 1...3 {
                let boundary = cycle * Double(loop)
                let before = SourceHero.Motion.progress(played: boundary - 1e-6, cycle: cycle)
                let after = SourceHero.Motion.progress(played: boundary, cycle: cycle)
                #expect(abs(before - after - 1) < 1e-4)
            }
        }
    }

    @Test func startsAtZero() {
        #expect(SourceHero.Motion.progress(played: 0, cycle: 15) == 0)
    }

    @Test func pauseKeepsPlace() {
        var clock = SourceHero.Motion.Clock()
        clock.resume(at: start)
        #expect(clock.elapsed(at: start.addingTimeInterval(7)) == 7)
        let atPause = SourceHero.Motion.progress(
            played: clock.elapsed(at: start.addingTimeInterval(7)), cycle: 15)

        clock.pause(at: start.addingTimeInterval(7))
        #expect(clock.elapsed(at: start.addingTimeInterval(17)) == 7)

        clock.resume(at: start.addingTimeInterval(17))
        #expect(
            SourceHero.Motion.progress(
                played: clock.elapsed(at: start.addingTimeInterval(17)), cycle: 15) == atPause)
        #expect(clock.elapsed(at: start.addingTimeInterval(18)) == 8)
    }

    @Test func repeatedResumeKeepsTime() {
        var clock = SourceHero.Motion.Clock()
        clock.resume(at: start)
        clock.resume(at: start.addingTimeInterval(3))
        #expect(clock.elapsed(at: start.addingTimeInterval(5)) == 5)
    }

    @Test func repeatedPauseKeepsTime() {
        var clock = SourceHero.Motion.Clock()
        clock.resume(at: start)
        clock.pause(at: start.addingTimeInterval(4))
        clock.pause(at: start.addingTimeInterval(9))
        #expect(clock.elapsed(at: start.addingTimeInterval(20)) == 4)
    }

    @Test func elapsedNeverRunsBackwards() {
        var clock = SourceHero.Motion.Clock()
        clock.resume(at: start)
        #expect(clock.elapsed(at: start.addingTimeInterval(-2)) == 0)
    }
}
