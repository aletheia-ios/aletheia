//
//  StoryProgressBarsTests.swift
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
@Suite("Story progress")
struct StoryProgressBarsTests {

    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func state(
        index: Int = 0, elapsed: TimeInterval = 0, resumed: Date = .now, playing: Bool = true, pop: Bool = false
    ) -> StoryProgressBarsView.State {
        StoryProgressBarsView.State(
            count: 4, index: index, elapsed: elapsed, resumed: resumed, playing: playing, duration: 10, pop: pop)
    }

    private func configured(_ next: StoryProgressBarsView.State) -> StoryProgressBarsView {
        let view = StoryProgressBarsView(frame: CGRect(x: 0, y: 0, width: 400, height: 3))
        view.update(next)
        view.layoutIfNeeded()
        return view
    }

    private func hosted(in window: UIWindow, _ view: StoryProgressBarsView) {
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        window.addSubview(view)
    }

    private func keys(_ layer: CALayer) -> Set<String> {
        Set(layer.animationKeys() ?? [])
    }

    private func value(_ layer: CALayer) -> Double? {
        layer.value(forKeyPath: StoryProgressMotion.keyPath) as? Double
    }

    @Test func fillsBeforeAtAndAfterIndex() {
        #expect(StoryProgressMotion.fill(bar: 0, index: 1, progress: 0.4) == 1)
        #expect(StoryProgressMotion.fill(bar: 1, index: 1, progress: 0.4) == 0.4)
        #expect(StoryProgressMotion.fill(bar: 2, index: 1, progress: 0.4) == 0)
    }

    @Test func progressCapsAtOne() {
        #expect(StoryProgressMotion.progress(played: 12, duration: 10) == 1)
        #expect(StoryProgressMotion.progress(played: -1, duration: 10) == 0)
        #expect(StoryProgressMotion.progress(played: 1, duration: 0) == 1)
    }

    @Test func pausedPlayedIsElapsed() {
        #expect(StoryProgressMotion.played(elapsed: 3, resumed: start, playing: false, at: start + 100) == 3)
    }

    @Test func playedAfterBackgroundMatchesStoryClock() {
        #expect(StoryProgressMotion.played(elapsed: 2, resumed: start, playing: true, at: start + 5) == 7)
    }

    @Test func remainingIsDurationMinusPlayed() {
        #expect(StoryProgressMotion.remaining(played: 4, duration: 10) == 6)
        #expect(StoryProgressMotion.remaining(played: 12, duration: 10) == 0)
    }

    @Test func fillAnimation() {
        let animation = StoryProgressMotion.fillAnimation(played: 4, duration: 10)
        #expect(animation.keyPath == "transform.scale.x")
        #expect(animation.fromValue as? Double == 0.4)
        #expect(animation.toValue as? Double == 1)
        #expect(animation.duration == 6)
        #expect(animation.isRemovedOnCompletion == false)
        #expect(animation.fillMode == .forwards)
    }

    @Test func frameRateIsCappedAt30() {
        let range = StoryProgressMotion.frameRate
        #expect(range.maximum == 30)
        #expect(range.preferred == 30)

        let fill = StoryProgressMotion.fillAnimation(played: 4, duration: 10).preferredFrameRateRange
        #expect(fill.minimum == range.minimum && fill.maximum == range.maximum && fill.preferred == range.preferred)

        let pop = StoryProgressMotion.pop(keyPath: StoryProgressMotion.popKeyPath, from: 1, to: 1.6)
            .preferredFrameRateRange
        #expect(pop.minimum == range.minimum && pop.maximum == range.maximum && pop.preferred == range.preferred)
    }

    @Test func noAnimationOutsideWindow() {
        let view = configured(state(index: 1))
        view.setRunning(true)
        #expect(view.fills.allSatisfy { keys($0).isEmpty })
    }

    @Test func animatesInWindowWhenRunning() {
        let window = UIWindow()
        let view = configured(state(index: 1))
        hosted(in: window, view)
        view.setRunning(true)
        #expect(keys(view.fills[1]) == ["fill"])
        #expect(keys(view.fills[0]).isEmpty)
        #expect(keys(view.fills[2]).isEmpty)
        #expect(value(view.fills[0]) == 1)
        #expect(value(view.fills[2]) == 0)
    }

    @Test func pauseKeepsFill() {
        let window = UIWindow()
        let view = configured(state(index: 1))
        hosted(in: window, view)
        view.setRunning(true)
        view.update(state(index: 1, elapsed: 4, playing: false))
        #expect(keys(view.fills[1]).isEmpty)
        #expect(value(view.fills[1]) == 0.4)
    }

    @Test func voiceOverStops() {
        let window = UIWindow()
        let view = configured(state(index: 1, playing: false))
        hosted(in: window, view)
        view.setRunning(true)
        #expect(view.fills.allSatisfy { keys($0).isEmpty })
    }

    @Test func windowDoesNotOverrideAPause() {
        let window = UIWindow()
        let view = configured(state(index: 1))
        hosted(in: window, view)
        view.setRunning(true)
        view.setRunning(false)
        view.removeFromSuperview()
        window.addSubview(view)
        #expect(view.fills.allSatisfy { keys($0).isEmpty })
    }

    @Test func reAddedAnimationStartsAtPlayed() {
        let window = UIWindow()
        let view = configured(state(index: 0, resumed: Date.now.addingTimeInterval(-2)))
        hosted(in: window, view)
        view.setRunning(true)
        view.removeFromSuperview()
        #expect(keys(view.fills[0]).isEmpty)
        window.addSubview(view)
        let animation = view.fills[0].animation(forKey: "fill") as? CABasicAnimation
        let from = animation?.fromValue as? Double ?? -1
        #expect(abs(from - 0.2) < 0.05)
    }

    @Test func popSpringsOnIndexChange() {
        let window = UIWindow()
        let view = configured(state(index: 0, pop: true))
        hosted(in: window, view)
        view.update(state(index: 1, pop: true))

        for track in [view.tracks[0], view.tracks[1]] {
            let spring = track.animation(forKey: "pop") as? CASpringAnimation
            #expect(keys(track) == ["pop"])
            #expect(abs((spring?.perceptualDuration ?? 0) - 0.45) < 0.001)
            #expect(abs((spring?.bounce ?? 0) - 0.4) < 0.001)
        }
        #expect(view.tracks[1].value(forKeyPath: StoryProgressMotion.popKeyPath) as? Double == 1.6)
        #expect(view.tracks[0].value(forKeyPath: StoryProgressMotion.popKeyPath) as? Double == 1)
        let fill = view.fills[0].animation(forKey: "pop") as? CASpringAnimation
        #expect(fill?.toValue as? Double == 1)
    }

    @Test func noPopWithoutIndexChange() {
        let window = UIWindow()
        let view = configured(state(index: 0, pop: true))
        hosted(in: window, view)
        view.update(state(index: 0, elapsed: 1, pop: true))
        #expect(view.tracks.allSatisfy { keys($0).isEmpty })
        #expect(view.fills.allSatisfy { keys($0).isEmpty })
    }
}
