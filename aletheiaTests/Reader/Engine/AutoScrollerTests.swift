//
//  AutoScrollerTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import CoreGraphics
import Testing
import UIKit
@testable import aletheia

@MainActor
@Suite("AutoScroller")
struct AutoScrollerTests {

    private func strip(at offset: CGFloat) -> UIScrollView {
        let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        scrollView.contentSize = CGSize(width: 100, height: 300)
        scrollView.contentOffset = CGPoint(x: 0, y: offset)
        return scrollView
    }

    @Test
    func advances() {
        let scrollView = strip(at: 0)
        let scroller = AutoScroller(scrollView: scrollView, speed: 300)
        scroller.start()
        defer { scroller.stop() }

        scroller.advance(to: 10)
        scroller.advance(to: 10.5)

        #expect(scrollView.contentOffset.y == 150)
        #expect(scroller.isRunning)
    }

    @Test
    func endsAtContentEnd() {
        let scrollView = strip(at: 200)
        let scroller = AutoScroller(scrollView: scrollView, speed: 300)
        var ended = false
        scroller.onReachedEnd = { ended = true }
        scroller.start()

        scroller.advance(to: 10)
        scroller.advance(to: 10.5)

        #expect(ended)
        #expect(!scroller.isRunning)
        #expect(scrollView.contentOffset.y == 200)
    }

    @Test(arguments: [(CGFloat(0), CGFloat(260)), (260, 260), (350, 350), (500, 500), (2_000, 500)])
    func clamp(requested: CGFloat, expected: CGFloat) {
        let speed = AutoScroller.clamp(requested)

        #expect(speed == expected)
    }
}
