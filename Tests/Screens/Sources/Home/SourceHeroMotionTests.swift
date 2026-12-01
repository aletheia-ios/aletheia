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
                let before = SourceHeroMotion.progress(played: boundary - 1e-6, cycle: cycle)
                let after = SourceHeroMotion.progress(played: boundary, cycle: cycle)
                #expect(abs(before - after - 1) < 1e-4)
            }
        }
    }

    @Test func startsAtZero() {
        #expect(SourceHeroMotion.progress(played: 0, cycle: 15) == 0)
    }

    @Test func pauseKeepsPlace() {
        var clock = SourceHeroMotion.Clock()
        clock.resume(at: start)
        #expect(clock.elapsed(at: start.addingTimeInterval(7)) == 7)
        let atPause = SourceHeroMotion.progress(
            played: clock.elapsed(at: start.addingTimeInterval(7)), cycle: 15)

        clock.pause(at: start.addingTimeInterval(7))
        #expect(clock.elapsed(at: start.addingTimeInterval(17)) == 7)

        clock.resume(at: start.addingTimeInterval(17))
        #expect(
            SourceHeroMotion.progress(
                played: clock.elapsed(at: start.addingTimeInterval(17)), cycle: 15) == atPause)
        #expect(clock.elapsed(at: start.addingTimeInterval(18)) == 8)
    }

    @Test func repeatedResumeKeepsTime() {
        var clock = SourceHeroMotion.Clock()
        clock.resume(at: start)
        clock.resume(at: start.addingTimeInterval(3))
        #expect(clock.elapsed(at: start.addingTimeInterval(5)) == 5)
    }

    @Test func repeatedPauseKeepsTime() {
        var clock = SourceHeroMotion.Clock()
        clock.resume(at: start)
        clock.pause(at: start.addingTimeInterval(4))
        clock.pause(at: start.addingTimeInterval(9))
        #expect(clock.elapsed(at: start.addingTimeInterval(20)) == 4)
    }

    @Test func elapsedNeverRunsBackwards() {
        var clock = SourceHeroMotion.Clock()
        clock.resume(at: start)
        #expect(clock.elapsed(at: start.addingTimeInterval(-2)) == 0)
    }

    @Test func shiftStaysWithinOneStrip() {
        for progress in [-0.02, 0, 0.25, 0.999, 1, 1.02, 3.5] {
            let shift = SourceHeroMotion.shift(progress: progress, strip: 300)
            #expect(shift <= 0)
            #expect(shift > -300)
        }
    }

    @Test func shiftMatchesProgressModuloStrip() {
        for progress in [0.25, 1.25, -0.75] {
            #expect(abs(SourceHeroMotion.shift(progress: progress, strip: 300) - (-75)) < 1e-9)
        }
    }

    @Test func shiftIsSeamlessAcrossLoop() {
        let cycle = 15.0
        let before = SourceHeroMotion.shift(
            progress: SourceHeroMotion.progress(played: cycle - 1e-6, cycle: cycle), strip: 300)
        let after = SourceHeroMotion.shift(
            progress: SourceHeroMotion.progress(played: cycle, cycle: cycle), strip: 300)
        #expect(abs(before - after) < 1e-2 || abs(abs(before - after) - 300) < 1e-2)
    }

    @Test func copiesCoverTheWidth() {
        for (strip, width) in [(100.0, 400.0), (400, 400), (1000, 400), (150, 400)] {
            let n = SourceHeroMotion.copies(strip: CGFloat(strip), width: CGFloat(width))
            #expect(CGFloat(n) * CGFloat(strip) - 2 * CGFloat(strip) >= CGFloat(width))
        }
    }

    @Test func noCopiesWithoutStrip() {
        #expect(SourceHeroMotion.copies(strip: 0, width: 400) == 0)
    }

    @Test func driftRunsOneStrip() {
        let values = SourceHeroMotion.driftValues(strip: 300)
        #expect(values.count == SourceHeroMotion.keyframes + 1)
        #expect(values.first == 0)
        #expect(abs(values.last! + 300) < 1e-9)
    }

    @Test func driftOnlyMovesLeft() {
        let values = SourceHeroMotion.driftValues(strip: 300)
        for (previous, next) in zip(values, values.dropFirst()) {
            #expect(next < previous)
        }
    }

    @Test func breatheLoops() {
        let values = SourceHeroMotion.breatheValues(strip: 300)
        #expect(values.first == 0)
        #expect(abs(values.last!) < 1e-9)
    }

    @Test func keyframesFollowOffset() {
        let cycle = 15.0
        for k in [0, 15, 30, 59] {
            let played = cycle * Double(k) / Double(SourceHeroMotion.keyframes)
            let offset = SourceHeroMotion.offset(played: played, cycle: cycle, strip: 300)
            let drift = SourceHeroMotion.driftValues(strip: 300)[k]
            let breathe = -300 * CGFloat(SourceHeroMotion.breathe(played: played))
            #expect(abs(offset - drift - breathe) < 1e-9)
        }
    }

    @Test func breatheKeyframesFollowBreathe() {
        for k in [0, 10, 30, 45] {
            let played = SourceHeroMotion.breathePeriod * Double(k) / Double(SourceHeroMotion.keyframes)
            let value = SourceHeroMotion.breatheValues(strip: 300)[k]
            #expect(abs(value - (-300 * CGFloat(SourceHeroMotion.breathe(played: played)))) < 1e-9)
        }
    }
}
