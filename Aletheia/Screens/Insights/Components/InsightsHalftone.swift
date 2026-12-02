//
//  InsightsHalftone.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import SwiftUI
import UIKit

struct InsightsHalftone: View {
    let colors: [Color]
    var offset: CGFloat = 0
    var seed = 0
    var strength = 1.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Light {
        let center: CGPoint
        let radius: CGFloat
        let color: Int
    }

    private enum Layout {
        static let frame: TimeInterval = 1.0 / 30
        static let spacing: CGFloat = 9
        static let floor: CGFloat = 0.16
        static let swell: CGFloat = 0.74
        static let near: CGFloat = 0.28
        static let faint: Double = 0.3
        static let glowReach: CGFloat = 1.6
        static let glowOpacity: Double = 0.28
        static let parallax: CGFloat = 0.3
        static let radius: CGFloat = 0.42
        static let edge: CGFloat = 0.1
        static let wander: CGFloat = 0.06
        static let limit = 3
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: Layout.frame, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let colors = Array(colors.prefix(Layout.limit))

            Canvas(rendersAsynchronously: true) { context, size in
                let lights = lights(size, time, count: colors.count)
                glow(in: context, lights: lights, colors: colors)
                dots(in: context, size: size, lights: lights, colors: colors)
            }
        }
        .background(Palette.canvas)
        .accessibilityHidden(true)
    }

    private func lights(_ size: CGSize, _ time: Double, count: Int) -> [Light] {
        let lift = offset * Layout.parallax
        return (0..<count).map { index in
            let phase = Double(index) * 2.1 + Double(seed) * 1.7
            let anchor =
                count > 1 ? Layout.edge + (1 - Layout.edge * 2) * CGFloat(index) / CGFloat(count - 1) : Layout.edge
            return Light(
                center: CGPoint(
                    x: size.width * ((index + seed).isMultiple(of: 2) ? 0.3 : 0.72)
                        + size.width * 0.18 * CGFloat(sin(time * 0.35 + phase)),
                    y: size.height * anchor + size.height * Layout.wander * CGFloat(cos(time * 0.28 + phase)) - lift),
                radius: size.width * Layout.radius,
                color: index)
        }
    }

    private func glow(in context: GraphicsContext, lights: [Light], colors: [Color]) {
        for light in lights {
            let reach = light.radius * Layout.glowReach
            let color = colors[light.color]
            context.fill(
                Path(ellipseIn: CGRect(x: light.center.x - reach, y: light.center.y - reach, width: reach * 2, height: reach * 2)),
                with: .radialGradient(
                    Gradient(colors: [color.opacity(Layout.glowOpacity * strength), color.opacity(0)]),
                    center: light.center, startRadius: 0, endRadius: reach))
        }
    }

    private func dots(in context: GraphicsContext, size: CGSize, lights: [Light], colors: [Color]) {
        guard !lights.isEmpty else { return }
        let spacing = Layout.spacing
        var near = Array(repeating: Path(), count: colors.count)
        var far = Array(repeating: Path(), count: colors.count)

        var y = spacing / 2
        while y < size.height {
            var x = spacing / 2
            while x < size.width {
                var total: CGFloat = 0
                var strongest: CGFloat = 0
                var tint = 0

                for light in lights {
                    let dx = x - light.center.x
                    let dy = y - light.center.y
                    let value = exp(-(dx * dx + dy * dy) / (light.radius * light.radius))
                    total += value
                    if value > strongest {
                        strongest = value
                        tint = light.color
                    }
                }

                let field = min(total, 1)
                let radius = spacing * 0.5 * (Layout.floor + Layout.swell * field)
                let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                if field > Layout.near {
                    near[tint].addEllipse(in: dot)
                } else {
                    far[tint].addEllipse(in: dot)
                }
                x += spacing
            }
            y += spacing
        }

        for index in colors.indices {
            context.fill(far[index], with: .color(colors[index].opacity(Layout.faint * strength)))
            context.fill(near[index], with: .color(colors[index].opacity(strength)))
        }
    }
}

final class HalftoneView: UIView {
    struct Setup: Equatable {
        let tints: [HalftoneTint]
        let seed: Int
        let strength: Double
        let size: CGSize
        let scale: CGFloat
    }

    private(set) var patterns: [CALayer] = []
    private(set) var moving: [[CALayer]] = []
    private var setup: Setup?
    private var tints: [HalftoneTint] = []
    private var seed = 0
    private var strength = 1.0
    private var scale: CGFloat = 1
    private var offset: CGFloat = 0
    private var requested = false
    private var running = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(tints: [UIColor], seed: Int, strength: Double, scale: CGFloat) {
        self.tints = tints.prefix(HalftoneMotion.limit).map {
            HalftoneTint($0.resolvedColor(with: traitCollection))
        }
        self.seed = seed
        self.strength = strength
        self.scale = scale
        build()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        build()
    }

    private func build() {
        let next = Setup(
            tints: tints, seed: seed, strength: strength, size: bounds.size, scale: scale)
        guard next != setup, next.size.width > 0, next.size.height > 0 else { return }
        setup = next

        patterns.forEach { $0.removeFromSuperlayer() }
        moving.forEach { $0.last?.removeFromSuperlayer() }
        patterns = []
        moving = []

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let r = HalftoneMotion.lightRadius(size: next.size)
        for (index, tint) in tints.enumerated() {
            let center = HalftoneMotion.base(
                index: index, count: tints.count, seed: seed, size: next.size)

            let reach = r * HalftoneMotion.glowReach
            let glow = CAGradientLayer()
            glow.type = .radial
            glow.startPoint = CGPoint(x: 0.5, y: 0.5)
            glow.endPoint = CGPoint(x: 1, y: 1)
            glow.colors = [
                tint.color.withAlphaComponent(CGFloat(HalftoneMotion.glowOpacity * strength)).cgColor,
                tint.color.withAlphaComponent(0).cgColor,
            ]
            glow.bounds = CGRect(x: 0, y: 0, width: reach * 2, height: reach * 2)
            glow.position = center
            layer.addSublayer(glow)

            var movers: [CALayer] = []
            for band in 0..<HalftoneMotion.bands {
                let pattern = CALayer()
                pattern.frame = bounds
                pattern.backgroundColor = UIColor(
                    patternImage: HalftoneTiles.tile(
                        radius: HalftoneMotion.dotRadius(field: HalftoneMotion.bandFields[band]),
                        tint: tint, scale: scale)
                ).cgColor
                pattern.opacity = Float(HalftoneMotion.bandOpacity(band: band) * strength)

                let spec = HalftoneMotion.mask(band: band, radius: r)
                let mask = CAGradientLayer()
                mask.type = .radial
                mask.startPoint = CGPoint(x: 0.5, y: 0.5)
                mask.endPoint = CGPoint(x: 1, y: 1)
                mask.bounds = CGRect(x: 0, y: 0, width: spec.radius * 2, height: spec.radius * 2)
                mask.position = center
                mask.colors = spec.stops.map { UIColor.black.withAlphaComponent($0.alpha).cgColor }
                mask.locations = spec.stops.map { NSNumber(value: Double($0.location)) }
                pattern.mask = mask

                layer.addSublayer(pattern)
                patterns.append(pattern)
                movers.append(mask)
            }
            movers.append(glow)
            moving.append(movers)
        }
        CATransaction.commit()
        restart()
    }

    func setOffset(_ offset: CGFloat) {
        guard offset != self.offset else { return }
        self.offset = offset
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, layers) in moving.enumerated() {
            layers.forEach { settle($0, index: index) }
        }
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        apply()
    }

    func setRunning(_ running: Bool) {
        requested = running
        apply()
    }

    private func apply() {
        let next = requested && window != nil
        guard next != running else { return }
        running = next
        restart()
    }

    private func settle(_ layer: CALayer, index: Int) {
        let size = bounds.size
        let x = running ? 0 : HalftoneMotion.driftX(index: index, seed: seed, size: size, time: 0)
        let y =
            (running ? 0 : HalftoneMotion.driftY(index: index, seed: seed, size: size, time: 0))
            - offset * HalftoneMotion.parallax
        layer.setValue(x, forKeyPath: "transform.translation.x")
        layer.setValue(y, forKeyPath: "transform.translation.y")
    }

    private func restart() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let now = Date.timeIntervalSinceReferenceDate
        for (index, layers) in moving.enumerated() {
            for layer in layers {
                layer.removeAllAnimations()
                settle(layer, index: index)
                if running {
                    for (key, animation) in HalftoneMotion.driftAnimations(
                        index: index, seed: seed, size: bounds.size, now: now)
                    {
                        layer.add(animation, forKey: key)
                    }
                }
            }
        }
        CATransaction.commit()
    }
}
