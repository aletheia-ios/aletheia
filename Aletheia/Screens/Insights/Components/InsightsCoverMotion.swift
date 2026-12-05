//
//  InsightsCoverMotion.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/12/2026.
//

import Foundation
import QuartzCore
import UIKit

enum InsightsCoverMotion {
    static let size = CGSize(width: 170, height: 244)
    static let radius: CGFloat = 14
    static let perspective: CGFloat = -InsightsCover.perspective / size.height
    static let frameRate = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
    static let keyframes = 60

    static let sway: Double = 7
    static let swayYRate: Double = 0.8
    static let swayXRate: Double = 0.6

    static var swayYPeriod: TimeInterval { 2 * .pi / swayYRate }
    static var swayXPeriod: TimeInterval { 2 * .pi / swayXRate }

    static func swayY(_ time: Double) -> Double {
        sway * .pi / 180 * sin(swayYRate * time)
    }

    static func swayX(_ time: Double) -> Double {
        sway / 2 * .pi / 180 * cos(swayXRate * time)
    }

    static var swayYValues: [Double] {
        (0...keyframes).map { k in swayY(swayYPeriod * Double(k) / Double(keyframes)) }
    }

    static var swayXValues: [Double] {
        (0...keyframes).map { k in swayX(swayXPeriod * Double(k) / Double(keyframes)) }
    }

    static let glarePeriod: TimeInterval = 4.5
    static let glareKeyTimes: [NSNumber] = [0, 0.35, 1]
    static let glareBreadth: CGFloat = 0.4
    static let glareLength: CGFloat = 1.6
    static let glareWidth: CGFloat = size.width * glareBreadth
    static let glareHeight: CGFloat = size.height * glareLength
    static let glareAngle: CGFloat = 20 * .pi / 180
    static let glareOpacity: CGFloat = 0.45
    // Private Core Animation name for plus-lighter (SwiftUI .plusLighter); if iOS drops it, the glare falls back to a normal blend.
    static let glareBlend = "plusL"
    static let missingGlyph: CGFloat = 28
    static let glareStart: CGFloat = -glareWidth
    static let glareEnd: CGFloat = size.width + glareWidth * 2

    static var glareValues: [CGFloat] {
        [glareStart, glareEnd, glareEnd]
    }

    static func isRunning(shown: Bool, reduceMotion: Bool, onScreen: Bool) -> Bool {
        shown && !reduceMotion && onScreen
    }

    static func swayAnimations(now: TimeInterval) -> [String: CAKeyframeAnimation] {
        let swayY = CAKeyframeAnimation(keyPath: "transform.rotation.y")
        swayY.values = swayYValues
        swayY.duration = swayYPeriod
        swayY.repeatCount = .infinity
        swayY.isAdditive = true
        swayY.isRemovedOnCompletion = false
        swayY.timeOffset = now.truncatingRemainder(dividingBy: swayYPeriod)
        swayY.preferredFrameRateRange = frameRate

        let swayX = CAKeyframeAnimation(keyPath: "transform.rotation.x")
        swayX.values = swayXValues
        swayX.duration = swayXPeriod
        swayX.repeatCount = .infinity
        swayX.isAdditive = true
        swayX.isRemovedOnCompletion = false
        swayX.timeOffset = now.truncatingRemainder(dividingBy: swayXPeriod)
        swayX.preferredFrameRateRange = frameRate

        return ["swayY": swayY, "swayX": swayX]
    }

    static func glareAnimation(now: TimeInterval) -> CAKeyframeAnimation {
        let glare = CAKeyframeAnimation(keyPath: "position.x")
        glare.values = glareValues
        glare.keyTimes = glareKeyTimes
        glare.duration = glarePeriod
        glare.calculationMode = .linear
        glare.repeatCount = .infinity
        glare.isRemovedOnCompletion = false
        glare.timeOffset = now.truncatingRemainder(dividingBy: glarePeriod)
        glare.preferredFrameRateRange = frameRate
        return glare
    }

    static var shimmerKeyTimes: [NSNumber] {
        [
            NSNumber(value: 0), NSNumber(value: ShimmerStyle.rest / ShimmerStyle.period),
            NSNumber(value: 1),
        ]
    }

    static var shimmerStarts: [CGPoint] {
        let start = CGPoint(x: ShimmerStyle.start, y: ShimmerStyle.start)
        let end = CGPoint(
            x: ShimmerStyle.point(progress: 1), y: ShimmerStyle.point(progress: 1))
        return [start, start, end]
    }

    static var shimmerEnds: [CGPoint] {
        shimmerStarts.map {
            CGPoint(x: $0.x + ShimmerStyle.band, y: $0.y + ShimmerStyle.band)
        }
    }

    static func shimmerAnimations(now: TimeInterval) -> [String: CAKeyframeAnimation] {
        let start = shimmerAnimation(
            keyPath: "startPoint", values: shimmerStarts, now: now)
        let end = shimmerAnimation(keyPath: "endPoint", values: shimmerEnds, now: now)
        return ["shimmerStart": start, "shimmerEnd": end]
    }

    private static func shimmerAnimation(
        keyPath: String, values: [CGPoint], now: TimeInterval
    ) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = values.map { NSValue(cgPoint: $0) }
        animation.keyTimes = shimmerKeyTimes
        animation.calculationMode = .linear
        animation.duration = ShimmerStyle.period
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        animation.timeOffset = now.truncatingRemainder(dividingBy: ShimmerStyle.period)
        animation.preferredFrameRateRange = frameRate
        return animation
    }
}
