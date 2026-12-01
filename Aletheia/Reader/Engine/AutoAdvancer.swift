//
//  AutoAdvancer.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import UIKit

@MainActor
final class AutoAdvancer {
    private weak var view: UIView?
    private var link: UIUpdateLink?
    private var lastTime: TimeInterval = 0
    private var elapsed: TimeInterval = 0
    private var published: Double = 1

    private(set) var isRunning = false
    private(set) var interval: TimeInterval

    var onFire: (() -> Bool)?
    var onProgress: ((Double) -> Void)?
    var onReachedEnd: (() -> Void)?

    private enum Publish {
        static let steps: Double = 200
    }

    init(view: UIView, interval: TimeInterval) {
        self.view = view
        self.interval = Self.clamp(interval)
    }

    func start() {
        guard !isRunning, let view else { return }

        isRunning = true
        lastTime = 0
        elapsed = 0
        publish(1)

        let link = UIUpdateLink(view: view, actionTarget: self, selector: #selector(step))
        link.requiresContinuousUpdates = true
        link.isEnabled = true
        self.link = link
    }

    func stop() {
        guard isRunning else { return }
        link?.isEnabled = false
        link = nil
        isRunning = false
        lastTime = 0
        elapsed = 0
        publish(1)
    }

    func reset() {
        guard isRunning else { return }
        lastTime = 0
        elapsed = 0
        publish(1)
    }

    func setInterval(_ value: TimeInterval) {
        interval = Self.clamp(value)
        reset()
    }

    func advance(to time: TimeInterval) {
        guard isRunning else { return }

        defer { lastTime = time }
        guard lastTime > 0 else { return }

        let delta = time - lastTime
        guard delta > 0 else { return }

        elapsed += delta

        guard elapsed >= interval else {
            publish(1 - elapsed / interval)
            return
        }

        elapsed = 0
        publish(1)

        guard onFire?() == false else { return }
        onReachedEnd?()
    }

    // MARK: Private

    @objc private func step(_ link: UIUpdateLink, _ info: UIUpdateInfo) {
        advance(to: info.modelTime)
    }

    private func publish(_ value: Double) {
        let clamped = min(max(0, value), 1)
        let quantised = (clamped * Publish.steps).rounded() / Publish.steps
        guard quantised != published else { return }
        published = quantised
        onProgress?(quantised)
    }

    static func clamp(_ value: TimeInterval) -> TimeInterval {
        min(
            max(ReaderConfiguration.Defaults.minAutoAdvanceInterval, value),
            ReaderConfiguration.Defaults.maxAutoAdvanceInterval
        )
    }
}
