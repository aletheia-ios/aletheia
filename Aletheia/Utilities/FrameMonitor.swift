//
//  FrameMonitor.swift
//  Aletheia
//
//  Created by Angelo Carasig on 16/10/2026.
//

import QuartzCore

@MainActor
final class FrameMonitor: NSObject {
    static let shared = FrameMonitor()
    static let flag = "AletheiaFrameMonitor"

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    func start() {
        guard link == nil, UserDefaults.standard.bool(forKey: Self.flag) else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        defer { last = link.timestamp }
        guard last > 0 else { return }

        let frame = link.targetTimestamp - link.timestamp
        let gap = link.timestamp - last
        if gap > frame * Layout.lateFactor {
            Signposts.hitch(milliseconds: Int(gap * 1000))
        }
    }

    private enum Layout {
        static let lateFactor = 1.5
    }
}
