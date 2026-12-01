//
//  FrameClock.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import UIKit

@MainActor
final class FrameClock {
    private let tick: (TimeInterval) -> Void
    private var link: UIUpdateLink?
    private var lastTime: TimeInterval = 0

    init(tick: @escaping (TimeInterval) -> Void) {
        self.tick = tick
    }

    func start(in view: UIView) {
        lastTime = 0

        let link = UIUpdateLink(view: view, actionTarget: self, selector: #selector(step))
        link.requiresContinuousUpdates = true
        link.isEnabled = true
        self.link = link
    }

    func stop() {
        link?.isEnabled = false
        link = nil
        lastTime = 0
    }

    func reset() {
        lastTime = 0
    }

    func delta(to time: TimeInterval) -> TimeInterval? {
        defer { lastTime = time }
        guard lastTime > 0 else { return nil }

        let delta = time - lastTime
        return delta > 0 ? delta : nil
    }

    @objc private func step(_ link: UIUpdateLink, _ info: UIUpdateInfo) {
        tick(info.modelTime)
    }
}
