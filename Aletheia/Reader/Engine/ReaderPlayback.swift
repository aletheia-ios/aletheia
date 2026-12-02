//
//  ReaderPlayback.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import UIKit

@MainActor
final class ReaderPlayback {
    weak var events: (any ReaderControllerEvents)?

    private var scroller: AutoScroller?
    private var advancer: AutoAdvancer?

    var isRunning: Bool {
        scroller?.isRunning ?? advancer?.isRunning ?? false
    }

    var hasScroller: Bool {
        scroller != nil
    }

    func start(
        _ configuration: ReaderConfiguration,
        in view: UIScrollView,
        step: @escaping () -> Bool
    ) {
        guard scroller == nil, advancer == nil else { return }

        guard configuration.mode.isContinuous else {
            let advancer = AutoAdvancer(view: view, interval: configuration.autoAdvanceInterval)
            advancer.onFire = { [weak self] in
                guard let self else { return false }
                return step() || events?.canContinue() == true
            }
            advancer.onProgress = { [weak self] progress in
                self?.events?.autoAdvanceProgressed(progress)
            }
            advancer.onReachedEnd = { [weak self] in
                self?.end()
            }
            advancer.start()
            self.advancer = advancer
            return
        }

        let scroller = AutoScroller(scrollView: view, speed: configuration.autoScrollSpeed)
        scroller.onReachedEnd = { [weak self] in
            self?.end()
        }
        scroller.start()
        self.scroller = scroller
    }

    func stop() {
        scroller?.stop()
        scroller = nil
        advancer?.stop()
        advancer = nil
    }

    func end() {
        stop()
        events?.autoScrollEnded()
    }

    func reset() {
        advancer?.reset()
    }

    func update(_ configuration: ReaderConfiguration) {
        scroller?.setSpeed(configuration.autoScrollSpeed)
        advancer?.setInterval(configuration.autoAdvanceInterval)
    }

    func dragBegan() {
        if advancer != nil {
            reset()
        } else if scroller != nil {
            end()
        }
    }
}
