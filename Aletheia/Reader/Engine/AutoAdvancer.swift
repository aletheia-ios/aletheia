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
    private lazy var clock = FrameClock { [weak self] time in self?.advance(to: time) }
    private var elapsed: TimeInterval = 0
    private var published: Double = 1

    private(set) var isRunning = false
    private var interval: TimeInterval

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
        elapsed = 0
        publish(1)
        clock.start(in: view)
    }

    func stop() {
        guard isRunning else { return }
        clock.stop()
        isRunning = false
        elapsed = 0
        publish(1)
    }

    func reset() {
        guard isRunning else { return }
        clock.reset()
        elapsed = 0
        publish(1)
    }

    func setInterval(_ value: TimeInterval) {
        interval = Self.clamp(value)
        reset()
    }

    func advance(to time: TimeInterval) {
        guard isRunning else { return }
        guard let delta = clock.delta(to: time) else { return }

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
