//
//  StoryProgressBars.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/12/2026.
//

import SwiftUI
import UIKit

enum StoryProgressMotion {
    static let keyPath = "transform.translation.x"
    static let popKeyPath = "transform.scale.y"
    static let frameRate = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
    static let barHeight: CGFloat = 3
    static let barSpacing: CGFloat = 4
    static let trackOpacity: CGFloat = 0.3
    static let activeScale: CGFloat = 1.6
    static let popDuration: TimeInterval = 0.45
    static let popBounce: CGFloat = 0.4

    static func played(elapsed: TimeInterval, resumed: Date, playing: Bool, at date: Date)
        -> TimeInterval
    {
        playing ? elapsed + max(0, date.timeIntervalSince(resumed)) : elapsed
    }

    static func progress(played: TimeInterval, duration: TimeInterval) -> Double {
        guard duration > 0 else { return 1 }
        return min(max(played / duration, 0), 1)
    }

    static func remaining(played: TimeInterval, duration: TimeInterval) -> TimeInterval {
        max(duration - played, 0)
    }

    static func fill(bar: Int, index: Int, progress: Double) -> Double {
        if bar < index { return 1 }
        if bar == index { return progress }
        return 0
    }

    static func offset(fill: Double, width: CGFloat) -> CGFloat {
        CGFloat(fill - 1) * width
    }

    static func fillAnimation(played: TimeInterval, duration: TimeInterval, width: CGFloat)
        -> CABasicAnimation
    {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = Double(
            offset(fill: progress(played: played, duration: duration), width: width))
        animation.toValue = 0.0
        animation.duration = remaining(played: played, duration: duration)
        animation.fillMode = .forwards
        animation.isRemovedOnCompletion = false
        animation.preferredFrameRateRange = frameRate
        return animation
    }

    static func pop(keyPath: String, from: Double, to: Double, isAdditive: Bool)
        -> CASpringAnimation
    {
        let animation = CASpringAnimation(perceptualDuration: popDuration, bounce: popBounce)
        animation.keyPath = keyPath
        animation.fromValue = from
        animation.toValue = to
        animation.isAdditive = isAdditive
        animation.duration = animation.settlingDuration
        animation.preferredFrameRateRange = frameRate
        return animation
    }
}

struct StoryProgressBars: View {
    let count: Int
    let index: Int
    let elapsed: TimeInterval
    let resumed: Date
    let playing: Bool
    let duration: TimeInterval
    let pop: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var onScreen = false

    var body: some View {
        StoryProgressBarsLayer(
            state: StoryProgressBarsView.State(
                count: count, index: index, elapsed: elapsed, resumed: resumed,
                playing: playing, duration: duration, pop: pop, animated: !reduceMotion),
            onScreen: onScreen
        )
        .frame(maxWidth: .infinity)
        .frame(height: StoryProgressMotion.barHeight)
        .onScreenChange { onScreen = $0 }
        .accessibilityHidden(true)
    }
}

private struct StoryProgressBarsLayer: UIViewRepresentable {
    let state: StoryProgressBarsView.State
    let onScreen: Bool

    func makeUIView(context: Context) -> StoryProgressBarsView {
        StoryProgressBarsView(frame: .zero)
    }

    func updateUIView(_ view: StoryProgressBarsView, context: Context) {
        view.update(state)
        view.setRunning(onScreen)
    }
}

final class StoryProgressBarsView: UIView {
    struct State: Equatable {
        var count: Int
        var index: Int
        var elapsed: TimeInterval
        var resumed: Date
        var playing: Bool
        var duration: TimeInterval
        var pop: Bool
        var animated: Bool
    }

    private(set) var tracks: [CALayer] = []
    private(set) var fills: [CALayer] = []
    private var state: State?
    private var requested = false
    private var running = false
    private var trackWidth: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ next: State) {
        guard next != state else { return }
        let previous = state

        if previous?.count != next.count {
            rebuild(count: next.count)
        }

        var popFrom: Int?
        if next.pop, let previous, previous.index != next.index {
            popFrom = previous.index
        }

        state = next
        restart(popFrom: popFrom)
    }

    func setRunning(_ running: Bool) {
        requested = running
        apply()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        apply()
    }

    private func apply() {
        let next = requested && window != nil
        guard next != running else { return }
        running = next
        restart(popFrom: nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let count = CGFloat(tracks.count)
        let width =
            count > 0 ? (bounds.width - StoryProgressMotion.barSpacing * (count - 1)) / count : 0
        let height = bounds.height
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (bar, track) in tracks.enumerated() {
            track.bounds = CGRect(x: 0, y: 0, width: width, height: height)
            track.position = CGPoint(
                x: CGFloat(bar) * (width + StoryProgressMotion.barSpacing) + width / 2,
                y: height / 2)
            fills[bar].bounds = track.bounds
            fills[bar].position = CGPoint(x: 0, y: height / 2)
        }
        CATransaction.commit()
        if width != trackWidth {
            trackWidth = width
            if state != nil {
                restart(popFrom: nil)
            }
        }
    }

    private func rebuild(count: Int) {
        for track in tracks {
            track.removeFromSuperlayer()
        }
        tracks = (0..<count).map { _ in
            let track = CALayer()
            track.backgroundColor =
                UIColor.white.withAlphaComponent(StoryProgressMotion.trackOpacity).cgColor
            track.cornerRadius = StoryProgressMotion.barHeight / 2
            track.masksToBounds = true
            return track
        }
        fills = tracks.map { track in
            let fill = CALayer()
            fill.backgroundColor = UIColor.white.cgColor
            fill.cornerRadius = StoryProgressMotion.barHeight / 2
            fill.anchorPoint = CGPoint(x: 0, y: 0.5)
            track.addSublayer(fill)
            return fill
        }
        for track in tracks {
            layer.addSublayer(track)
        }
        setNeedsLayout()
    }

    private func shown(_ layer: CALayer, _ keyPath: String) -> Double {
        let value = (layer.presentation() ?? layer).value(forKeyPath: keyPath) as? Double
        return value ?? 0
    }

    private func restart(popFrom: Int?) {
        guard let state else { return }
        let played = StoryProgressMotion.played(
            elapsed: state.elapsed, resumed: state.resumed, playing: state.playing, at: .now)
        let progress = StoryProgressMotion.progress(played: played, duration: state.duration)
        let shownOffsets = fills.map { shown($0, StoryProgressMotion.keyPath) }
        let shownScales = tracks.map { shown($0, StoryProgressMotion.popKeyPath) }

        let newOffsets = tracks.indices.map { bar in
            Double(
                StoryProgressMotion.offset(
                    fill: StoryProgressMotion.fill(
                        bar: bar, index: state.index, progress: progress), width: trackWidth))
        }
        let newScales = tracks.indices.map { bar in
            state.pop && bar == state.index ? Double(StoryProgressMotion.activeScale) : 1
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for bar in tracks.indices {
            fills[bar].removeAnimation(forKey: "fill")
            fills[bar].removeAnimation(forKey: "pop")
            tracks[bar].removeAnimation(forKey: "pop")
            fills[bar].setValue(newOffsets[bar], forKeyPath: StoryProgressMotion.keyPath)
            tracks[bar].setValue(newScales[bar], forKeyPath: StoryProgressMotion.popKeyPath)
        }

        if running && state.playing && progress < 1 && fills.indices.contains(state.index) {
            fills[state.index].add(
                StoryProgressMotion.fillAnimation(
                    played: played, duration: state.duration, width: trackWidth),
                forKey: "fill")
        }

        if popFrom != nil, state.animated, window != nil {
            for bar in fills.indices {
                let delta = shownOffsets[bar] - newOffsets[bar]
                if abs(delta) > 0.5 {
                    fills[bar].add(
                        StoryProgressMotion.pop(
                            keyPath: StoryProgressMotion.keyPath, from: delta, to: 0,
                            isAdditive: true),
                        forKey: "pop")
                }
            }
            for bar in tracks.indices {
                let delta = shownScales[bar] - newScales[bar]
                if abs(delta) > 0.001 {
                    tracks[bar].add(
                        StoryProgressMotion.pop(
                            keyPath: StoryProgressMotion.popKeyPath, from: delta, to: 0,
                            isAdditive: true),
                        forKey: "pop")
                }
            }
        }
        CATransaction.commit()
    }
}
