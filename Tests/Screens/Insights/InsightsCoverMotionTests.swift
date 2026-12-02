//
//  InsightsCoverMotionTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import Foundation
import Kingfisher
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
        animations += InsightsCoverMotion.shimmerAnimations(now: 0).values
        for animation in animations {
            #expect(animation.preferredFrameRateRange == expected)
        }
    }

    @Test func shimmerRestsThenSweeps() throws {
        let animations = InsightsCoverMotion.shimmerAnimations(now: 0)
        let start = try #require(animations["shimmerStart"])
        let end = try #require(animations["shimmerEnd"])
        #expect(start.keyPath == "startPoint")
        #expect(end.keyPath == "endPoint")
        #expect(start.duration == 1.75)
        #expect(start.keyTimes?.map(\.doubleValue) == [0, 0.25 / 1.75, 1])
        #expect(end.keyTimes?.map(\.doubleValue) == [0, 0.25 / 1.75, 1])

        let starts = (start.values as? [NSValue])?.map(\.cgPointValue) ?? []
        let ends = (end.values as? [NSValue])?.map(\.cgPointValue) ?? []
        let expectedStarts = [CGPoint(x: -0.3, y: -0.3), CGPoint(x: -0.3, y: -0.3), CGPoint(x: 1, y: 1)]
        let expectedEnds = [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 0), CGPoint(x: 1.3, y: 1.3)]
        #expect(starts.count == 3 && ends.count == 3)
        for (value, expected) in zip(starts + ends, expectedStarts + expectedEnds) {
            #expect(abs(value.x - expected.x) < 1e-9 && abs(value.y - expected.y) < 1e-9)
        }
        #expect(abs(-0.3 + 1 * 1.3 - 1) < 1e-9)
    }

    @Test func shimmerPhaseFollowsWallClock() {
        let animations = InsightsCoverMotion.shimmerAnimations(now: 1000)
        let expected = 1000.truncatingRemainder(dividingBy: 1.75)
        #expect(abs((animations["shimmerStart"]?.timeOffset ?? -1) - expected) < 1e-9)
        #expect(abs((animations["shimmerEnd"]?.timeOffset ?? -1) - expected) < 1e-9)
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

    private func cover() -> InsightsCoverView {
        let view = InsightsCoverView(frame: CGRect(origin: .zero, size: InsightsCoverMotion.size))
        view.configure(url: nil, modifier: .referer(nil), scale: 3)
        return view
    }

    private func host(_ view: UIView) -> UIWindow {
        let window = UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        window.addSubview(view)
        return window
    }

    private func cardKeys(_ view: InsightsCoverView) -> Set<String> {
        Set(view.card.layer.animationKeys() ?? [])
    }

    private func glareKeys(_ view: InsightsCoverView) -> Set<String> {
        Set(view.glare.animationKeys() ?? [])
    }

    @Test func noAnimationOutsideWindow() {
        let view = cover()
        view.setRunning(true)
        #expect(cardKeys(view).isEmpty)
        #expect(glareKeys(view).isEmpty)
    }

    @Test func animatesInWindowWhenRunning() {
        let view = cover()
        let window = host(view)
        view.setRunning(true)
        #expect(cardKeys(view) == ["swayY", "swayX"])
        #expect(glareKeys(view) == ["glare"])
        withExtendedLifetime(window) {}
    }

    @Test func noAnimationWithReduceMotion() {
        let view = cover()
        let window = host(view)
        view.setRunning(InsightsCoverMotion.isRunning(shown: true, reduceMotion: true, onScreen: true))
        #expect(cardKeys(view).isEmpty)
        #expect(glareKeys(view).isEmpty)
        #expect(view.glare.position.x == InsightsCoverMotion.glareStart)
        withExtendedLifetime(window) {}
    }

    @Test func noAnimationUntilShown() {
        let view = cover()
        let window = host(view)
        view.setRunning(InsightsCoverMotion.isRunning(shown: false, reduceMotion: false, onScreen: true))
        #expect(cardKeys(view).isEmpty)
        #expect(glareKeys(view).isEmpty)
        withExtendedLifetime(window) {}
    }

    @Test func pausesWhenLeavingWindow() {
        let view = cover()
        let window = host(view)
        view.setRunning(true)
        view.removeFromSuperview()
        #expect(cardKeys(view).isEmpty)
        #expect(glareKeys(view).isEmpty)
        window.addSubview(view)
        #expect(cardKeys(view) == ["swayY", "swayX"])
        #expect(glareKeys(view) == ["glare"])
    }

    @Test func pausesOffScreen() {
        let view = cover()
        let window = host(view)
        view.setRunning(true)
        view.setRunning(InsightsCoverMotion.isRunning(shown: true, reduceMotion: false, onScreen: false))
        #expect(cardKeys(view).isEmpty)
        #expect(glareKeys(view).isEmpty)
        withExtendedLifetime(window) {}
    }

    @Test func windowDoesNotOverrideAPause() {
        let view = cover()
        let window = host(view)
        view.setRunning(true)
        view.setRunning(false)
        view.removeFromSuperview()
        window.addSubview(view)
        #expect(cardKeys(view).isEmpty)
        #expect(glareKeys(view).isEmpty)
    }

    @Test func perspectiveIsOnTheParent() {
        let view = cover()
        #expect(view.layer.sublayerTransform.m34 == InsightsCoverMotion.perspective)
        #expect(view.card.layer.cornerRadius == 14)
        #expect(view.card.clipsToBounds)
    }

    @Test func sameSetupKeepsImage() {
        let view = cover()
        view.image.image = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }
        view.configure(url: nil, modifier: .referer(nil), scale: 3)
        #expect(view.image.image != nil)
        view.configure(url: nil, modifier: .referer(nil), scale: 2)
        #expect(view.image.image == nil)
    }

    private func shimmerKeys(_ view: InsightsCoverView) -> Set<String> {
        Set(view.shimmerMask.animationKeys() ?? [])
    }

    private func oneByOne() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }
    }

    private final class FakeCovers {
        var cachedImage: UIImage?
        var completions: [(Result<UIImage, KingfisherError>) -> Void] = []
        var requests = 0

        var loader: CoverLoader {
            CoverLoader(
                cached: { _, _ in self.cachedImage },
                retrieve: { _, _, completion in
                    self.requests += 1
                    self.completions.append(completion)
                    return nil
                })
        }
    }

    private func loadingCover(_ fake: FakeCovers, path: String = "/cover-a", scale: CGFloat = 3)
        -> InsightsCoverView
    {
        let view = InsightsCoverView(
            frame: CGRect(origin: .zero, size: InsightsCoverMotion.size), loader: fake.loader)
        view.configure(url: URL(fileURLWithPath: path), modifier: .referer(nil), scale: scale)
        return view
    }

    @Test func shimmersWhileLoading() {
        let fake = FakeCovers()
        let view = loadingCover(fake)
        let window = host(view)
        view.setRunning(true)
        #expect(view.loading)
        #expect(shimmerKeys(view) == ["shimmerStart", "shimmerEnd"])
        #expect(view.placeholder.layer.mask === view.shimmerMask)
        withExtendedLifetime(window) {}
    }

    @Test func shimmerStopsOnLoad() {
        let fake = FakeCovers()
        let view = loadingCover(fake)
        let window = host(view)
        view.setRunning(true)
        fake.completions[0](.success(oneByOne()))
        #expect(shimmerKeys(view).isEmpty)
        #expect(view.placeholder.layer.mask == nil)
        #expect(view.image.image != nil)
        withExtendedLifetime(window) {}
    }

    @Test func shimmerStopsOnFailure() {
        let fake = FakeCovers()
        let view = loadingCover(fake)
        let window = host(view)
        view.setRunning(true)
        fake.completions[0](.failure(.imageSettingError(reason: .emptySource)))
        #expect(shimmerKeys(view).isEmpty)
        #expect(view.missing.isHidden == false)
        withExtendedLifetime(window) {}
    }

    @Test func noShimmerWithReduceMotion() {
        let fake = FakeCovers()
        let view = loadingCover(fake)
        let window = host(view)
        view.setReduceMotion(true)
        view.setRunning(InsightsCoverMotion.isRunning(shown: true, reduceMotion: true, onScreen: true))
        #expect(shimmerKeys(view).isEmpty)
        #expect(view.placeholder.layer.mask == nil)
        #expect(abs(view.placeholder.alpha - 0.55) < 1e-6)
        withExtendedLifetime(window) {}
    }

    @Test func shimmerPausesOffWindow() {
        let fake = FakeCovers()
        let view = loadingCover(fake)
        let window = host(view)
        view.setRunning(true)
        view.removeFromSuperview()
        #expect(shimmerKeys(view).isEmpty)
        #expect(view.placeholder.layer.mask === view.shimmerMask)
        withExtendedLifetime(window) {}
    }

    @Test func noShimmerWithoutURL() {
        let view = cover()
        let window = host(view)
        view.setRunning(true)
        #expect(shimmerKeys(view).isEmpty)
        withExtendedLifetime(window) {}
    }

    @Test func cachedCoverShowsWithoutPlaceholder() {
        let fake = FakeCovers()
        fake.cachedImage = oneByOne()
        let view = loadingCover(fake)
        #expect(view.image.image != nil)
        #expect(!view.loading)
        #expect(view.placeholder.layer.mask == nil)
        #expect(fake.requests == 0)
    }

    @Test func staleCompletionIsIgnored() {
        let fake = FakeCovers()
        let view = loadingCover(fake, path: "/cover-a")
        let window = host(view)
        view.setRunning(true)
        view.configure(url: URL(fileURLWithPath: "/cover-b"), modifier: .referer(nil), scale: 3)
        view.configure(url: URL(fileURLWithPath: "/cover-a"), modifier: .referer(nil), scale: 3)
        #expect(fake.completions.count == 3)

        fake.completions[0](.failure(.imageSettingError(reason: .emptySource)))
        #expect(view.loading)
        #expect(view.missing.isHidden)
        #expect(shimmerKeys(view) == ["shimmerStart", "shimmerEnd"])

        fake.completions[2](.success(oneByOne()))
        #expect(view.image.image != nil)
        #expect(view.missing.isHidden)
        withExtendedLifetime(window) {}
    }

    @Test func successHidesTheMissingGlyph() {
        let fake = FakeCovers()
        let view = loadingCover(fake, path: "/cover-a")
        fake.completions[0](.failure(.imageSettingError(reason: .emptySource)))
        #expect(view.missing.isHidden == false)
        view.configure(url: URL(fileURLWithPath: "/cover-b"), modifier: .referer(nil), scale: 3)
        fake.completions[1](.success(oneByOne()))
        #expect(view.missing.isHidden)
    }
}
