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

    private enum Limit {
        static let frames: Duration = .seconds(2)
    }

    @Test
    func endsAtContentEnd() async throws {
        let scene = try #require(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.isHidden = false
        let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        scrollView.contentSize = CGSize(width: 100, height: 300)
        scrollView.contentOffset = CGPoint(x: 0, y: 200)
        window.addSubview(scrollView)
        defer { window.isHidden = true }

        let scroller = AutoScroller(scrollView: scrollView, speed: 300)

        let ended = await withCheckedContinuation { continuation in
            let resume = Once { continuation.resume(returning: $0) }
            scroller.onReachedEnd = { resume(true) }
            scroller.start()
            Task {
                try? await Task.sleep(for: Limit.frames)
                resume(false)
            }
        }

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

@MainActor
private final class Once {
    private var body: ((Bool) -> Void)?

    init(_ body: @escaping (Bool) -> Void) {
        self.body = body
    }

    func callAsFunction(_ value: Bool) {
        body?(value)
        body = nil
    }
}
