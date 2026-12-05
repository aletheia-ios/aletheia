//
//  SourceHeroMotionTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import Foundation
import QuartzCore
import Testing
import UIKit

@testable import Aletheia

@MainActor
@Suite("SourceHero motion")
struct SourceHeroMotionTests {

    private func configure(_ view: CoverWallView, covers: [URL?], scale: CGFloat = 3) {
        view.configure(
            covers: covers, source: FakeSource(), coverWidth: 160, width: 400, height: 400,
            cycle: 15, scale: scale)
    }

    @Test func reconfigureKeepsStripOrigin() {
        let view = CoverWallView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        configure(view, covers: [nil, nil, nil])
        view.strip.layer.setValue(-120, forKeyPath: SourceHeroMotion.keyPath)
        configure(view, covers: [nil, nil])
        #expect(abs(view.strip.center.x - view.strip.bounds.width / 2 - (-320)) < 1e-6)
    }

    @Test func sameSetupKeepsViews() {
        let view = CoverWallView(frame: .zero)
        configure(view, covers: [nil, nil])
        let before = view.strip.subviews
        configure(view, covers: [nil, nil])
        let after = view.strip.subviews
        #expect(before.count == after.count)
        #expect(zip(before, after).allSatisfy { $0 === $1 })
    }

    @Test func scaleChangeRebuilds() {
        let view = CoverWallView(frame: .zero)
        configure(view, covers: [nil, nil], scale: 2)
        let before = view.strip.subviews
        configure(view, covers: [nil, nil], scale: 3)
        let after = view.strip.subviews
        #expect(!(before.first! === after.first!))
    }

    @Test func oneImageViewPerSlot() {
        let view = CoverWallView(frame: .zero)
        configure(view, covers: [nil, nil])
        #expect(view.strip.subviews.count == 2 * SourceHeroMotion.copies(strip: 320, width: 400))
    }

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

    @Test func copiesCoverTheWidth() {
        for (strip, width) in [(100.0, 400.0), (400, 400), (1000, 400), (150, 400), (133, 400)] {
            let n = SourceHeroMotion.copies(strip: CGFloat(strip), width: CGFloat(width))
            #expect(
                CGFloat(n) * CGFloat(strip)
                    - (2 + CGFloat(SourceHeroMotion.breatheAmplitude)) * CGFloat(strip)
                    >= CGFloat(width))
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

    @Test func noAnimationOutsideWindow() {
        let view = CoverWallView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        configure(view, covers: [nil, nil])
        view.setRunning(true)
        #expect(Set(view.strip.layer.animationKeys() ?? []).isEmpty)
    }

    @Test func animatesInWindow() {
        let window = UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        let view = CoverWallView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        configure(view, covers: [nil, nil])
        window.addSubview(view)
        view.setRunning(true)
        #expect(Set(view.strip.layer.animationKeys() ?? []) == ["drift", "breathe"])
    }

    @Test func pausesWhenLeavingWindow() {
        let window = UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        let view = CoverWallView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        configure(view, covers: [nil, nil])
        window.addSubview(view)
        view.setRunning(true)
        view.removeFromSuperview()
        #expect(Set(view.strip.layer.animationKeys() ?? []).isEmpty)
        window.addSubview(view)
        #expect(Set(view.strip.layer.animationKeys() ?? []) == ["drift", "breathe"])
    }

    @Test func windowDoesNotOverrideAPause() {
        let window = UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        let view = CoverWallView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        configure(view, covers: [nil, nil])
        window.addSubview(view)
        view.setRunning(true)
        view.setRunning(false)
        view.removeFromSuperview()
        window.addSubview(view)
        #expect(Set(view.strip.layer.animationKeys() ?? []).isEmpty)
    }

    @Test func keyPathIsTranslationX() {
        #expect(SourceHeroMotion.keyPath == "transform.translation.x")
    }

    @Test func animationsAreDriftAndBreathe() {
        #expect(
            Set(SourceHeroMotion.animations(strip: 300, cycle: 15, played: 7).keys) == [
                "drift", "breathe",
            ])
    }

    @Test func driftAnimation() throws {
        let drift = try #require(
            SourceHeroMotion.animations(strip: 300, cycle: 15, played: 7)["drift"])
        #expect(drift.keyPath == SourceHeroMotion.keyPath)
        #expect(drift.duration == 15)
        #expect(drift.timeOffset == 7)
        #expect(drift.isAdditive == false)
        #expect(drift.repeatCount == .infinity)
        #expect(drift.isRemovedOnCompletion == false)
        #expect(drift.values as? [CGFloat] == SourceHeroMotion.driftValues(strip: 300))
        #expect(drift.preferredFrameRateRange.maximum == SourceHeroMotion.frameRate.maximum)
        #expect(drift.preferredFrameRateRange.minimum == SourceHeroMotion.frameRate.minimum)
        #expect(drift.preferredFrameRateRange.preferred == SourceHeroMotion.frameRate.preferred)
    }

    @Test func breatheAnimation() throws {
        let breathe = try #require(
            SourceHeroMotion.animations(strip: 300, cycle: 15, played: 7)["breathe"])
        #expect(breathe.keyPath == SourceHeroMotion.keyPath)
        #expect(breathe.duration == SourceHeroMotion.breathePeriod)
        #expect(breathe.timeOffset == 7)
        #expect(breathe.isAdditive == true)
        #expect(breathe.repeatCount == .infinity)
        #expect(breathe.isRemovedOnCompletion == false)
        #expect(breathe.values as? [CGFloat] == SourceHeroMotion.breatheValues(strip: 300))
        #expect(breathe.preferredFrameRateRange.maximum == SourceHeroMotion.frameRate.maximum)
        #expect(breathe.preferredFrameRateRange.minimum == SourceHeroMotion.frameRate.minimum)
        #expect(breathe.preferredFrameRateRange.preferred == SourceHeroMotion.frameRate.preferred)
    }

    @Test func frameRateIsCappedAt30() {
        #expect(SourceHeroMotion.frameRate.maximum == 30)
        #expect(SourceHeroMotion.frameRate.preferred == 30)
    }

    @Test func breatheKeyframesFollowBreathe() {
        for k in [0, 10, 30, 45] {
            let played =
                SourceHeroMotion.breathePeriod * Double(k) / Double(SourceHeroMotion.keyframes)
            let value = SourceHeroMotion.breatheValues(strip: 300)[k]
            #expect(abs(value - (-300 * CGFloat(SourceHeroMotion.breathe(played: played)))) < 1e-9)
        }
    }
}
