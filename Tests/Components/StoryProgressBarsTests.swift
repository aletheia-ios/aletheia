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
    private let trackWidth: CGFloat = 97

    private func state(
        index: Int = 0, elapsed: TimeInterval = 0, resumed: Date = .now, playing: Bool = true,
        pop: Bool = false,
        animated: Bool = true
    ) -> StoryProgressBarsView.State {
        StoryProgressBarsView.State(
            count: 4, index: index, elapsed: elapsed, resumed: resumed, playing: playing,
            duration: 10, pop: pop,
            animated: animated)
    }

    private func configured(_ next: StoryProgressBarsView.State) -> StoryProgressBarsView {
        let view = StoryProgressBarsView(frame: CGRect(x: 0, y: 0, width: 400, height: 3))
        view.update(next)
        view.layoutIfNeeded()
        return view
    }

    private func host(_ view: UIView) -> UIWindow {
        let window = UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        window.addSubview(view)
        return window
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

    @Test func offsetSlidesTheFullFill() {
        #expect(StoryProgressMotion.offset(fill: 1, width: 100) == 0)
        #expect(StoryProgressMotion.offset(fill: 0, width: 100) == -100)
        #expect(abs(StoryProgressMotion.offset(fill: 0.4, width: 100) - -60) < 1e-9)
    }

    @Test func progressCapsAtOne() {
        #expect(StoryProgressMotion.progress(played: 12, duration: 10) == 1)
        #expect(StoryProgressMotion.progress(played: -1, duration: 10) == 0)
        #expect(StoryProgressMotion.progress(played: 1, duration: 0) == 1)
    }

    @Test func pausedPlayedIsElapsed() {
        #expect(
            StoryProgressMotion.played(elapsed: 3, resumed: start, playing: false, at: start + 100)
                == 3)
    }

    @Test func playedAfterBackgroundMatchesStoryClock() {
        #expect(
            StoryProgressMotion.played(elapsed: 2, resumed: start, playing: true, at: start + 5)
                == 7)
    }

    @Test func remainingIsDurationMinusPlayed() {
        #expect(StoryProgressMotion.remaining(played: 4, duration: 10) == 6)
        #expect(StoryProgressMotion.remaining(played: 12, duration: 10) == 0)
    }

    @Test func fillAnimation() {
        let animation = StoryProgressMotion.fillAnimation(played: 4, duration: 10, width: 100)
        #expect(animation.keyPath == "transform.translation.x")
        #expect(abs((animation.fromValue as? Double ?? 0) - -60) < 1e-9)
        #expect(animation.toValue as? Double == 0)
        #expect(animation.duration == 6)
        #expect(animation.isRemovedOnCompletion == false)
        #expect(animation.fillMode == .forwards)
    }

    @Test func frameRateIsCappedAt30() {
        let range = StoryProgressMotion.frameRate

        let fill = StoryProgressMotion.fillAnimation(played: 4, duration: 10, width: 100)
            .preferredFrameRateRange
        #expect(
            fill.minimum == range.minimum && fill.maximum == range.maximum
                && fill.preferred == range.preferred)

        let pop = StoryProgressMotion.pop(
            keyPath: StoryProgressMotion.popKeyPath, from: 1, to: 1.6, isAdditive: false
        )
        .preferredFrameRateRange
        #expect(
            pop.minimum == range.minimum && pop.maximum == range.maximum
                && pop.preferred == range.preferred)
    }

    @Test func noAnimationOutsideWindow() {
        let view = configured(state(index: 1))
        view.setRunning(true)
        #expect(view.fills.allSatisfy { keys($0).isEmpty })
    }

    @Test func animatesInWindowWhenRunning() {
        let view = configured(state(index: 1))
        let window = host(view)
        view.setRunning(true)
        #expect(keys(view.fills[1]) == ["fill"])
        #expect(keys(view.fills[0]).isEmpty)
        #expect(keys(view.fills[2]).isEmpty)
        #expect(value(view.fills[0]) == 0)
        #expect(value(view.fills[2]) == Double(-trackWidth))
        withExtendedLifetime(window) {}
    }

    @Test func pauseKeepsFill() {
        let view = configured(state(index: 1))
        let window = host(view)
        view.setRunning(true)
        view.update(state(index: 1, elapsed: 4, playing: false))
        #expect(keys(view.fills[1]).isEmpty)
        #expect(
            value(view.fills[1]) == Double(StoryProgressMotion.offset(fill: 0.4, width: trackWidth))
        )
        withExtendedLifetime(window) {}
    }

    @Test func voiceOverStops() {
        let view = configured(state(index: 1, playing: false))
        let window = host(view)
        view.setRunning(true)
        #expect(view.fills.allSatisfy { keys($0).isEmpty })
        withExtendedLifetime(window) {}
    }

    @Test func windowDoesNotOverrideAPause() {
        let view = configured(state(index: 1))
        let window = host(view)
        view.setRunning(true)
        view.setRunning(false)
        view.removeFromSuperview()
        window.addSubview(view)
        #expect(view.fills.allSatisfy { keys($0).isEmpty })
        withExtendedLifetime(window) {}
    }

    @Test func reAddedAnimationStartsAtPlayed() {
        let view = configured(state(index: 0, resumed: Date.now.addingTimeInterval(-2)))
        let window = host(view)
        view.setRunning(true)
        view.removeFromSuperview()
        #expect(keys(view.fills[0]).isEmpty)
        window.addSubview(view)
        let animation = view.fills[0].animation(forKey: "fill") as? CABasicAnimation
        let from = animation?.fromValue as? Double ?? -1
        #expect(abs(from - Double(StoryProgressMotion.offset(fill: 0.2, width: trackWidth))) < 0.5)
        withExtendedLifetime(window) {}
    }

    @Test func popSpringsOnIndexChange() {
        let view = configured(state(index: 0, pop: true))
        let window = host(view)
        view.update(state(index: 1, pop: true))

        for track in [view.tracks[0], view.tracks[1]] {
            let spring = track.animation(forKey: "pop") as? CASpringAnimation
            #expect(keys(track) == ["pop"])
            #expect(spring?.isAdditive == true)
            #expect(abs((spring?.perceptualDuration ?? 0) - 0.45) < 0.001)
            #expect(abs((spring?.bounce ?? 0) - 0.4) < 0.001)
        }
        #expect(view.tracks[1].value(forKeyPath: StoryProgressMotion.popKeyPath) as? Double == 1.6)
        #expect(view.tracks[0].value(forKeyPath: StoryProgressMotion.popKeyPath) as? Double == 1)
        withExtendedLifetime(window) {}
    }

    @Test func noPopWithoutIndexChange() {
        let view = configured(state(index: 0, pop: true))
        let window = host(view)
        view.update(state(index: 0, elapsed: 1, pop: true))
        #expect(view.tracks.allSatisfy { keys($0).isEmpty })
        #expect(view.fills.allSatisfy { keys($0).isEmpty })
        withExtendedLifetime(window) {}
    }

    @Test func trackClipsARoundFill() {
        let view = configured(state(index: 0, elapsed: 0.5, playing: false))
        let window = host(view)
        #expect(view.tracks.allSatisfy { $0.masksToBounds })
        for (track, fill) in zip(view.tracks, view.fills) {
            #expect(fill.bounds.width == track.bounds.width)
            #expect(fill.cornerRadius == StoryProgressMotion.barHeight / 2)
        }
        withExtendedLifetime(window) {}
    }

    @Test func backTapSpringsBothBars() {
        let view = configured(state(index: 0, pop: true))
        let window = host(view)
        view.setRunning(true)
        view.update(state(index: 2, elapsed: 5, pop: true))
        view.update(state(index: 1, pop: true))

        for bar in [1, 2] {
            let spring = view.fills[bar].animation(forKey: "pop") as? CASpringAnimation
            #expect(spring?.isAdditive == true)
            #expect(spring?.keyPath == "transform.translation.x")
        }
        #expect(view.fills[0].animation(forKey: "pop") == nil)
        #expect(value(view.fills[2]) == Double(-trackWidth))
        withExtendedLifetime(window) {}
    }

    @Test func newActiveBarSprings() {
        let view = configured(state(index: 0, pop: true))
        let window = host(view)
        view.setRunning(true)
        view.update(state(index: 2, elapsed: 5, pop: true))
        view.update(state(index: 1, pop: true))
        #expect(keys(view.fills[1]) == ["fill", "pop"])
        withExtendedLifetime(window) {}
    }

    @Test func noPopWithReduceMotion() {
        let view = configured(state(index: 0, pop: true, animated: false))
        let window = host(view)
        view.setRunning(true)
        view.update(state(index: 2, elapsed: 5, pop: true, animated: false))
        view.update(state(index: 1, pop: true, animated: false))
        #expect(view.tracks.allSatisfy { !keys($0).contains("pop") })
        #expect(view.fills.allSatisfy { !keys($0).contains("pop") })
        #expect(view.tracks[1].value(forKeyPath: StoryProgressMotion.popKeyPath) as? Double == 1.6)
        withExtendedLifetime(window) {}
    }

    @Test func widthChangeRecomputesOffsets() {
        let view = configured(state(index: 1, elapsed: 4, playing: false))
        let window = host(view)
        view.frame = CGRect(x: 0, y: 0, width: 200, height: 3)
        view.layoutIfNeeded()
        let narrow = (200 - StoryProgressMotion.barSpacing * 3) / 4
        #expect(
            value(view.fills[1]) == Double(StoryProgressMotion.offset(fill: 0.4, width: narrow)))
        #expect(value(view.fills[2]) == Double(-narrow))
        withExtendedLifetime(window) {}
    }
}
