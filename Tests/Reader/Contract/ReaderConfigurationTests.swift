//
//  ReaderConfigurationTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("ReaderConfiguration")
struct ReaderConfigurationTests {

    @Test
    func defaults() {
        let configuration = ReaderConfiguration()

        #expect(configuration.mode == .leftToRight)
        #expect(configuration.dim == 0)
        #expect(configuration.chromeTint == ReaderConfiguration.Defaults.chromeTint)
        #expect(configuration.horizontalPadding == 0)
        #expect(!configuration.grayscale)
        #expect(configuration.warmth == 0)
        #expect(!configuration.keepScreenOn)
        #expect(configuration.autoScrollSpeed == ReaderConfiguration.Defaults.autoScrollSpeed)
        #expect(
            configuration.autoAdvanceInterval == ReaderConfiguration.Defaults.autoAdvanceInterval)
        #expect(configuration.prefetchCount == ReaderConfiguration.Defaults.prefetchCount)
        #expect(configuration.windowSize == ReaderConfiguration.Defaults.windowSize)
        #expect(configuration.preloadThreshold == ReaderConfiguration.Defaults.preloadThreshold)
    }

    @Test
    func defaultsInRange() {
        typealias Defaults = ReaderConfiguration.Defaults

        #expect(
            (Defaults.minAutoScrollSpeed...Defaults.maxAutoScrollSpeed).contains(
                Defaults.autoScrollSpeed))
        #expect(
            (Defaults.minAutoAdvanceInterval...Defaults.maxAutoAdvanceInterval).contains(
                Defaults.autoAdvanceInterval))
        #expect(
            (Defaults.minPrefetchCount...Defaults.maxPrefetchCount).contains(Defaults.prefetchCount)
        )
        #expect(Defaults.chromeTint <= Defaults.maxChromeTint)
    }

    @Test(arguments: ["webtoon", "manhwa", "manhua", "longstrip", "webcomic"])
    func stripTag(tag: String) {
        let mode = Orientation.unknown.resolved(tags: [tag, "action"])

        #expect(mode == .infinite)
    }

    @Test
    func noStripTag() {
        let mode = Orientation.unknown.resolved(tags: ["action"])

        #expect(mode == .leftToRight)
    }

    @Test
    func chosenWins() {
        let mode = Orientation.rightToLeft.resolved(tags: ["webtoon"])

        #expect(mode == .rightToLeft)
    }

    @Test(arguments: [
        (Orientation.infinite, true, true),
        (.vertical, true, false),
        (.leftToRight, false, false),
        (.rightToLeft, false, false),
        (.unknown, false, false),
    ])
    func axis(mode: Orientation, vertical: Bool, continuous: Bool) {
        #expect(mode.isVertical == vertical)
        #expect(mode.isHorizontal == !vertical)
        #expect(mode.isContinuous == continuous)
        #expect(mode.isPaged == !continuous)
        #expect(mode.isRightToLeft == (mode == .rightToLeft))
    }

    @Test
    func unknownLabel() {
        #expect(Orientation.unknown.resolved == .leftToRight)
        #expect(Orientation.unknown.label == Orientation.leftToRight.label)
        #expect(Orientation.unknown.summary == Orientation.leftToRight.summary)
    }

    @Test
    func fallbackRatio() {
        #expect(
            Orientation.infinite.fallbackPageRatio == ReaderConfiguration.Defaults.stripPageRatio)
        #expect(
            Orientation.rightToLeft.fallbackPageRatio == ReaderConfiguration.Defaults.pagedPageRatio
        )
    }

    @Test
    func darkness() {
        let max = ReaderConfiguration.Defaults.maxChromeTint
        let percent = { (value: Double) in value.formatted(.percent.precision(.fractionLength(0))) }

        #expect(ReaderConfiguration.darkness(0) == percent(0))
        #expect(ReaderConfiguration.darkness(max / 2) == percent(0.5))
        #expect(ReaderConfiguration.darkness(max) == percent(1))
        #expect(ReaderConfiguration.darkness(max * 2) == percent(1))
    }
}
