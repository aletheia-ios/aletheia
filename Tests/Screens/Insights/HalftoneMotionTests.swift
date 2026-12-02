//
//  HalftoneMotionTests.swift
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
@Suite("Halftone motion")
struct HalftoneMotionTests {

    private let size = CGSize(width: 440, height: 956)

    @Test func lightCentresMatchCanvasFormula() {
        for t in [0.0, 3, 17] {
            for index in 0..<2 {
                let phase = Double(index) * 2.1 + 3 * 1.7
                let anchor = 0.1 + 0.8 * Double(index)
                let x = 440 * (((index + 3) % 2 == 0) ? 0.3 : 0.72) + 440 * 0.18 * sin(t * 0.35 + phase)
                let y = 956 * anchor + 956 * 0.06 * cos(t * 0.28 + phase) - 50 * 0.3
                let center = HalftoneMotion.center(
                    index: index, count: 2, seed: 3, size: size, time: t, offset: 50)
                #expect(abs(center.x - x) < 1e-6)
                #expect(abs(center.y - y) < 1e-6)
            }
        }
    }

    @Test func bandDistanceInvertsField() {
        let r: CGFloat = 184.8
        for field in [0.75, 0.5, 0.28] {
            let d = HalftoneMotion.distance(field: field, radius: r)
            #expect(abs(exp(-Double(d * d / (r * r))) - field) < 1e-6)
        }
        let e = HalftoneMotion.edges(radius: r)
        #expect(e.first == 0)
        #expect(e.count == HalftoneMotion.nearBands + 1)
        for (previous, next) in zip(e, e.dropFirst()) {
            #expect(next > previous)
        }
    }

    @Test func masksCrossfadeTheirNeighbours() {
        let r: CGFloat = 184.8
        let masks = (0..<HalftoneMotion.nearBands).map { HalftoneMotion.mask(band: $0, radius: r) }
        for mask in masks {
            let locations = mask.stops.map(\.location)
            for (previous, next) in zip(locations, locations.dropFirst()) {
                #expect(next >= previous)
            }
            #expect(locations.allSatisfy { $0 >= 0 && $0 <= 1 })
            #expect(mask.stops.last?.alpha == 0)
        }
        for j in 0..<(HalftoneMotion.nearBands - 1) {
            let outer = masks[j].stops.suffix(2)
            let inner = masks[j + 1].stops[1...2]
            for (a, b) in zip(outer, inner) {
                #expect(abs(a.location * masks[j].radius - b.location * masks[j + 1].radius) < 1e-4)
            }
            #expect(outer.map(\.alpha) == [1, 0])
            #expect(inner.map(\.alpha) == [0, 1])
        }
    }

    @Test func dotsShrinkOutward() {
        let radii = HalftoneMotion.bandFields.map { HalftoneMotion.dotRadius(field: $0) }
        for (previous, next) in zip(radii, radii.dropFirst()) {
            #expect(next < previous)
        }
        #expect(abs(HalftoneMotion.dotRadius(field: 0) - 9 * 0.5 * 0.16) < 1e-6)
    }

    @Test func driftIsAdditive() {
        let animations = HalftoneMotion.driftAnimations(index: 1, seed: 2, size: size, now: 0)
        #expect(Set(animations.keys) == ["driftX", "driftY"])
        let x = animations["driftX"]
        let y = animations["driftY"]
        #expect(x?.keyPath == "transform.translation.x")
        #expect(y?.keyPath == "transform.translation.y")
        #expect(x?.duration == 2 * Double.pi / 0.35)
        #expect(y?.duration == 2 * Double.pi / 0.28)
        for animation in [x, y] {
            #expect(animation?.isAdditive == true)
            #expect(animation?.repeatCount == .infinity)
            #expect(animation?.isRemovedOnCompletion == false)
            #expect((animation?.values as? [CGFloat])?.count == 61)
        }
        let xValues = x?.values as? [CGFloat] ?? []
        for k in [0, 13, 60] {
            let time = (2 * Double.pi / 0.35) * Double(k) / 60
            #expect(abs(xValues[k] - HalftoneMotion.driftX(index: 1, seed: 2, size: size, time: time)) < 1e-6)
        }
    }

    @Test func driftPhaseFollowsWallClock() {
        let now: TimeInterval = 812_345.6
        let animations = HalftoneMotion.driftAnimations(index: 1, seed: 2, size: size, now: now)
        let x = animations["driftX"]!
        let y = animations["driftY"]!
        #expect(abs(x.timeOffset - now.truncatingRemainder(dividingBy: HalftoneMotion.driftXPeriod)) < 1e-9)
        #expect(abs(y.timeOffset - now.truncatingRemainder(dividingBy: HalftoneMotion.driftYPeriod)) < 1e-9)
        #expect(
            abs(
                HalftoneMotion.driftX(index: 1, seed: 2, size: size, time: x.timeOffset)
                    - HalftoneMotion.driftX(index: 1, seed: 2, size: size, time: now)) < 1e-6)
        #expect(
            abs(
                HalftoneMotion.driftY(index: 1, seed: 2, size: size, time: y.timeOffset)
                    - HalftoneMotion.driftY(index: 1, seed: 2, size: size, time: now)) < 1e-6)
    }

    @Test func frameRateIsCapped15to30() {
        for animation in HalftoneMotion.driftAnimations(index: 0, seed: 0, size: size, now: 0).values {
            #expect(animation.preferredFrameRateRange == CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30))
        }
    }

    @Test func tilesAreCached() {
        let tint = HalftoneTint(.systemRed)
        let first = HalftoneTiles.tile(radius: 2, tint: tint, scale: 3)
        let second = HalftoneTiles.tile(radius: 2, tint: tint, scale: 3)
        #expect(first.cgImage === second.cgImage)
        #expect(first.cgImage !== HalftoneTiles.tile(radius: 3, tint: tint, scale: 3).cgImage)
        #expect(first.size == CGSize(width: 9, height: 9))
        #expect(first.scale == 3)
    }

    private func dynamicTint() -> UIColor {
        UIColor { traits in traits.userInterfaceStyle == .dark ? .systemRed : .systemBlue }
    }

    private func lightWindow(_ view: UIView) -> UIWindow {
        let window = UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: 440, height: 956)
        window.overrideUserInterfaceStyle = .light
        window.addSubview(view)
        return window
    }

    @Test func forcedDarkResolvesTheDarkVariant() {
        let view = HalftoneView(frame: CGRect(origin: .zero, size: size))
        let window = lightWindow(view)
        view.configure(tints: [dynamicTint()], seed: 0, strength: 1, scale: 3, style: .dark)
        view.layoutIfNeeded()
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        #expect(view.resolvedTints[0] == HalftoneTint(UIColor.systemRed.resolvedColor(with: dark)))
        withExtendedLifetime(window) {}
    }

    @Test func reResolvesOnTraitChange() {
        let view = HalftoneView(frame: CGRect(origin: .zero, size: size))
        let window = lightWindow(view)
        view.configure(tints: [dynamicTint()], seed: 0, strength: 1, scale: 3, style: .unspecified)
        view.layoutIfNeeded()
        let light = UITraitCollection(userInterfaceStyle: .light)
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        #expect(view.resolvedTints[0] == HalftoneTint(UIColor.systemBlue.resolvedColor(with: light)))

        let before = view.patterns
        view.traitOverrides.userInterfaceStyle = .dark
        view.updateTraitsIfNeeded()
        #expect(view.resolvedTints[0] == HalftoneTint(UIColor.systemRed.resolvedColor(with: dark)))
        #expect(zip(before, view.patterns).allSatisfy { $0 !== $1 })
        withExtendedLifetime(window) {}
    }

    @Test func farBandIsDrawnOnce() {
        let view = halftone(colors: [.systemRed, .systemBlue, .systemGreen])
        let window = host(view)
        view.setRunning(true)
        let far = try? #require(view.far)
        #expect(far != nil)
        #expect(view.layer.sublayers?.filter { $0.opacity == Float(HalftoneMotion.faint) }.count == 1)
        #expect(far?.mask == nil)
        #expect(far?.frame == view.bounds)
        #expect(far.map { ($0.animationKeys() ?? []).isEmpty } == true)
        #expect(view.patterns.allSatisfy { $0.mask != nil && $0.opacity == 1 })
        withExtendedLifetime(window) {}
    }

    @Test func bandFieldsAreMidpoints() {
        let expected = [0.875, 0.625, 0.39, 0.14]
        for (value, midpoint) in zip(HalftoneMotion.bandFields, expected) {
            #expect(abs(value - midpoint) < 1e-9)
        }
    }

    @Test func masksWorkForAnyBandCount() {
        for band in 0..<HalftoneMotion.nearBands {
            let mask = HalftoneMotion.mask(band: band, radius: 184.8)
            let locations = mask.stops.map(\.location)
            for (previous, next) in zip(locations, locations.dropFirst()) {
                #expect(next >= previous)
            }
            #expect(locations.allSatisfy { $0 >= 0 && $0 <= 1 })
            #expect(mask.stops.last?.alpha == 0)
        }
    }

    @Test func runningNeedsMotionAndScreen() {
        for reduceMotion in [false, true] {
            for onScreen in [false, true] {
                #expect(
                    HalftoneMotion.isRunning(reduceMotion: reduceMotion, onScreen: onScreen)
                        == (!reduceMotion && onScreen))
            }
        }
    }

    private func halftone(
        seed: Int = 0, colors: [UIColor] = [.systemRed, .systemBlue]
    ) -> HalftoneView {
        let view = HalftoneView(frame: CGRect(origin: .zero, size: size))
        view.configure(tints: colors, seed: seed, strength: 1, scale: 3, style: .unspecified)
        view.layoutIfNeeded()
        return view
    }

    private func host(_ view: UIView) -> UIWindow {
        let window = UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: 440, height: 956)
        window.addSubview(view)
        return window
    }

    private func animationKeys(_ layers: [CALayer]) -> [Set<String>] {
        layers.map { Set($0.animationKeys() ?? []) }
    }

    private func drifting(_ view: HalftoneView) -> [[CALayer]] {
        view.glows.indices.map { index -> [CALayer] in
            view.masks[index] + [view.glows[index]]
        }
    }

    private func isStill(_ view: HalftoneView) -> Bool {
        let layers = view.layer.sublayers ?? []
        let masks = view.patterns.compactMap(\.mask)
        return (layers + masks).allSatisfy { ($0.animationKeys() ?? []).isEmpty }
    }

    @Test func layerCountIsBounded() {
        let two = halftone().layer.sublayers?.count ?? 0
        let three = halftone(colors: [.systemRed, .systemBlue, .systemGreen, .systemTeal, .systemPink])
            .layer.sublayers?.count ?? 0
        let twoExpected = 2 * HalftoneMotion.nearBands + 2 + 1
        let threeExpected = 3 * HalftoneMotion.nearBands + 3 + 1
        #expect(two == twoExpected)
        #expect(three == threeExpected)
        #expect(three <= 3 * 4 + 3)
    }

    @Test func patternLayersShareGridOrigin() {
        let view = halftone()
        #expect(view.patterns.allSatisfy { $0.frame == view.bounds })
        view.setOffset(240)
        #expect(view.patterns.allSatisfy { $0.frame == view.bounds })
    }

    @Test func parallaxSetsModelOffset() {
        let view = halftone()
        let window = host(view)
        view.setRunning(true)
        view.setOffset(100)
        for layers in drifting(view) {
            for layer in layers {
                let y = layer.value(forKeyPath: "transform.translation.y") as? NSNumber
                #expect(abs((y?.doubleValue ?? 0) + 30) < 1e-6)
                #expect(Set(layer.animationKeys() ?? []) == ["driftX", "driftY"])
            }
        }
        #expect(view.patterns.allSatisfy { ($0.animationKeys() ?? []).isEmpty })
        withExtendedLifetime(window) {}
    }

    @Test func animatesInWindowWhenRunning() {
        let view = halftone()
        let window = host(view)
        view.setRunning(true)
        for layers in drifting(view) {
            #expect(animationKeys(layers).allSatisfy { $0 == ["driftX", "driftY"] })
        }
        withExtendedLifetime(window) {}
    }

    @Test func noAnimationOutsideWindow() {
        let view = halftone()
        view.setRunning(true)
        #expect(isStill(view))
    }

    @Test func pausesWhenLeavingWindow() {
        let view = halftone()
        let window = host(view)
        view.setRunning(true)
        view.removeFromSuperview()
        #expect(isStill(view))
        window.addSubview(view)
        #expect(animationKeys(drifting(view)[0]).allSatisfy { $0 == ["driftX", "driftY"] })
    }

    @Test func pausesOffScreen() {
        let view = halftone()
        let window = host(view)
        view.setRunning(true)
        view.setRunning(HalftoneMotion.isRunning(reduceMotion: false, onScreen: false))
        #expect(isStill(view))
        withExtendedLifetime(window) {}
    }

    @Test func windowDoesNotOverrideAPause() {
        let view = halftone()
        let window = host(view)
        view.setRunning(true)
        view.setRunning(false)
        view.removeFromSuperview()
        window.addSubview(view)
        #expect(isStill(view))
    }

    @Test func reduceMotionAddsNoAnimations() {
        let view = halftone()
        let window = host(view)
        view.setRunning(HalftoneMotion.isRunning(reduceMotion: true, onScreen: true))
        #expect(isStill(view))
        let x = drifting(view)[0][0].value(forKeyPath: "transform.translation.x") as? NSNumber
        let expected = HalftoneMotion.driftX(index: 0, seed: 0, size: size, time: 0)
        #expect(abs(CGFloat(x?.doubleValue ?? 0) - expected) < 1e-6)
        withExtendedLifetime(window) {}
    }

    @Test func sameSetupKeepsLayers() {
        let view = halftone()
        let before = view.layer.sublayers ?? []
        view.configure(tints: [.systemRed, .systemBlue], seed: 0, strength: 1, scale: 3, style: .unspecified)
        view.setOffset(80)
        let same = view.layer.sublayers ?? []
        #expect(zip(before, same).allSatisfy { $0 === $1 })

        view.configure(tints: [.systemRed, .systemBlue], seed: 1, strength: 1, scale: 3, style: .unspecified)
        let changed = view.layer.sublayers ?? []
        #expect(zip(same, changed).allSatisfy { $0 !== $1 })
    }

    @Test func masksFollowTheirBand() {
        let view = halftone()
        let mask = view.masks[0][0]
        let spec = HalftoneMotion.mask(band: 0, radius: HalftoneMotion.lightRadius(size: size))
        #expect(abs(mask.bounds.width / 2 - spec.radius) < 1e-6)
        let locations = mask.locations?.map(\.doubleValue) ?? []
        #expect(locations.count == spec.stops.count)
        for (location, stop) in zip(locations, spec.stops) {
            #expect(abs(location - Double(stop.location)) < 1e-6)
        }
    }
}
