//
//  AutoScroller.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import UIKit

@MainActor
final class AutoScroller {
    private weak var scrollView: UIScrollView?
    private lazy var clock = FrameClock { [weak self] time in self?.advance(to: time) }

    private(set) var isRunning = false
    private var speed: CGFloat

    var onReachedEnd: (() -> Void)?

    init(scrollView: UIScrollView, speed: CGFloat) {
        self.scrollView = scrollView
        self.speed = Self.clamp(speed)
    }

    func start() {
        guard !isRunning, let scrollView else { return }

        isRunning = true
        clock.start(in: scrollView)
    }

    func stop() {
        guard isRunning else { return }
        clock.stop()
        isRunning = false
    }

    func setSpeed(_ value: CGFloat) {
        speed = Self.clamp(value)
    }

    func advance(to time: TimeInterval) {
        guard let scrollView, isRunning else { return }
        guard let delta = clock.delta(to: time) else { return }

        var offset = scrollView.contentOffset
        offset.y += speed * delta

        let clamped = clamp(offset, in: scrollView)
        if clamped == scrollView.contentOffset {
            stop()
            onReachedEnd?()
            return
        }

        scrollView.setContentOffset(clamped, animated: false)
    }

    private func clamp(_ offset: CGPoint, in scrollView: UIScrollView) -> CGPoint {
        let maxX = max(0, scrollView.contentSize.width - scrollView.bounds.width)
        let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height)

        return CGPoint(
            x: min(max(0, offset.x), maxX),
            y: min(max(0, offset.y), maxY)
        )
    }

    static func clamp(_ speed: CGFloat) -> CGFloat {
        min(
            max(ReaderConfiguration.Defaults.minAutoScrollSpeed, speed),
            ReaderConfiguration.Defaults.maxAutoScrollSpeed
        )
    }
}
