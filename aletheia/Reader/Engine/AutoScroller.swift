//
//  AutoScroller.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import UIKit

@MainActor
final class AutoScroller {
    private weak var scrollView: UIScrollView?
    private var link: UIUpdateLink?
    private var lastTime: TimeInterval = 0

    private(set) var isRunning = false
    private(set) var speed: CGFloat

    var onReachedEnd: (() -> Void)?

    init(scrollView: UIScrollView, speed: CGFloat) {
        self.scrollView = scrollView
        self.speed = Self.clamp(speed)
    }

    func start() {
        guard !isRunning, let scrollView else { return }

        isRunning = true
        lastTime = 0

        let link = UIUpdateLink(view: scrollView, actionTarget: self, selector: #selector(step))
        link.requiresContinuousUpdates = true
        link.isEnabled = true
        self.link = link
    }

    func stop() {
        guard isRunning else { return }
        link?.isEnabled = false
        link = nil
        isRunning = false
    }

    func setSpeed(_ value: CGFloat) {
        speed = Self.clamp(value)
    }

    func advance(to time: TimeInterval) {
        guard let scrollView, isRunning else { return }

        defer { lastTime = time }
        guard lastTime > 0 else { return }

        let delta = time - lastTime
        guard delta > 0 else { return }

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

    @objc private func step(_ link: UIUpdateLink, _ info: UIUpdateInfo) {
        advance(to: info.modelTime)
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
