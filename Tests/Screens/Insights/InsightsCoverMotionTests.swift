//
//  InsightsCoverMotionTests.swift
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
@Suite("Insights cover motion")
struct InsightsCoverMotionTests {

    @Test func swayKeyframesFollowFormula() {
        let yValues = InsightsCoverMotion.swayYValues
        let xValues = InsightsCoverMotion.swayXValues
        for k in [0, 7, 30, 60] {
            let tY = (2 * Double.pi / 0.8) * Double(k) / 60
            let tX = (2 * Double.pi / 0.6) * Double(k) / 60
            #expect(abs(yValues[k] - 7 * Double.pi / 180 * sin(0.8 * tY)) < 1e-9)
            #expect(abs(xValues[k] - 3.5 * Double.pi / 180 * cos(0.6 * tX)) < 1e-9)
        }
    }

    @Test func swayPeriods() {
        #expect(InsightsCoverMotion.swayYPeriod == 2 * Double.pi / 0.8)
        #expect(InsightsCoverMotion.swayXPeriod == 2 * Double.pi / 0.6)

        let animations = InsightsCoverMotion.swayAnimations(now: 0)
        let y = animations["swayY"]
        let x = animations["swayX"]
        #expect(y?.keyPath == "transform.rotation.y")
        #expect(y?.duration == InsightsCoverMotion.swayYPeriod)
        #expect(x?.keyPath == "transform.rotation.x")
        #expect(x?.duration == InsightsCoverMotion.swayXPeriod)
        for animation in [y, x] {
            #expect(animation?.isAdditive == true)
            #expect(animation?.repeatCount == .infinity)
            #expect(animation?.isRemovedOnCompletion == false)
        }
    }

    @Test func swayPhaseFollowsWallClock() {
        let animations = InsightsCoverMotion.swayAnimations(now: 1000)
        #expect(
            abs(
                (animations["swayY"]?.timeOffset ?? -1)
                    - 1000.truncatingRemainder(dividingBy: 2 * Double.pi / 0.8)) < 1e-9)
        #expect(
            abs(
                (animations["swayX"]?.timeOffset ?? -1)
                    - 1000.truncatingRemainder(dividingBy: 2 * Double.pi / 0.6)) < 1e-9)
        #expect(
            abs(InsightsCoverMotion.glareAnimation(now: 1000).timeOffset - 1000.truncatingRemainder(dividingBy: 4.5))
                < 1e-9)
    }

    @Test func glareSweepsThenRests() {
        let glare = InsightsCoverMotion.glareAnimation(now: 0)
        #expect(glare.keyPath == "position.x")
        #expect(glare.keyTimes == [0, 0.35, 1])
        #expect(glare.duration == 4.5)
        #expect(glare.values as? [CGFloat] == [-68, 306, 306])
        #expect(glare.repeatCount == .infinity)
    }

    @Test func frameRateIsCappedAt30() {
        let expected = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        var animations: [CAKeyframeAnimation] = [InsightsCoverMotion.glareAnimation(now: 0)]
        animations += InsightsCoverMotion.swayAnimations(now: 0).values
        for animation in animations {
            #expect(animation.preferredFrameRateRange == expected)
        }
    }

    @Test func runningNeedsShownMotionAndScreen() {
        for shown in [false, true] {
            for reduceMotion in [false, true] {
                for onScreen in [false, true] {
                    let running = InsightsCoverMotion.isRunning(
                        shown: shown, reduceMotion: reduceMotion, onScreen: onScreen)
                    #expect(running == (shown && !reduceMotion && onScreen))
                }
            }
        }
    }
}
