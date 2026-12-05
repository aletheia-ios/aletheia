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
    @State private var onScreen = false

    var body: some View {
        HalftoneLayer(
            colors: colors, offset: offset, seed: seed, strength: strength,
            running: HalftoneMotion.isRunning(reduceMotion: reduceMotion, onScreen: onScreen)
        )
        .onScreenChange { onScreen = $0 }
        .background(Palette.canvas)
        .accessibilityHidden(true)
    }
}

private struct HalftoneLayer: UIViewRepresentable {
    let colors: [Color]
    let offset: CGFloat
    let seed: Int
    let strength: Double
    let running: Bool

    func makeUIView(context: Context) -> HalftoneView {
        HalftoneView(frame: .zero)
    }

    func updateUIView(_ view: HalftoneView, context: Context) {
        view.configure(
            tints: colors.map { UIColor($0) }, seed: seed, strength: strength,
            scale: context.environment.displayScale,
            style: context.environment.colorScheme == .dark ? .dark : .light)
        view.setOffset(offset)
        view.setRunning(running)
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

    private(set) var glows: [CAGradientLayer] = []
    private(set) var masks: [[CAGradientLayer]] = []
    private(set) var patterns: [CALayer] = []
    private(set) var far: CALayer?
    private(set) var resolvedTints: [HalftoneTint] = []
    private var setup: Setup?
    private var colors: [UIColor] = []
    private var style: UIUserInterfaceStyle = .unspecified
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
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self])
        {
            (view: HalftoneView, _) in
            view.build()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        tints: [UIColor], seed: Int, strength: Double, scale: CGFloat, style: UIUserInterfaceStyle
    ) {
        self.colors = Array(tints.prefix(HalftoneMotion.limit))
        self.style = style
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
        let traits = traitCollection.modifyingTraits { traits in
            if style != .unspecified {
                traits.userInterfaceStyle = style
            }
        }
        resolvedTints = colors.map { HalftoneTint($0.resolvedColor(with: traits)) }
        let next = Setup(
            tints: resolvedTints, seed: seed, strength: strength, size: bounds.size, scale: scale)
        guard next != setup, next.size.width > 0, next.size.height > 0 else { return }
        setup = next

        for glow in glows {
            glow.removeFromSuperlayer()
        }
        far?.removeFromSuperlayer()
        for pattern in patterns {
            pattern.removeFromSuperlayer()
        }
        glows = []
        masks = []
        patterns = []
        far = nil

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let r = HalftoneMotion.lightRadius(size: next.size)
        let count = resolvedTints.count
        for (index, tint) in resolvedTints.enumerated() {
            let center = HalftoneMotion.base(
                index: index, count: count, seed: seed, size: next.size)
            let reach = r * HalftoneMotion.glowReach
            let glow = CAGradientLayer()
            glow.type = .radial
            glow.startPoint = CGPoint(x: 0.5, y: 0.5)
            glow.endPoint = CGPoint(x: 1, y: 1)
            glow.colors = [
                tint.color.withAlphaComponent(CGFloat(HalftoneMotion.glowOpacity * strength))
                    .cgColor,
                tint.color.withAlphaComponent(0).cgColor,
            ]
            glow.bounds = CGRect(x: 0, y: 0, width: reach * 2, height: reach * 2)
            glow.position = center
            layer.addSublayer(glow)
            glows.append(glow)
        }

        if let tint = resolvedTints.first {
            let far = CALayer()
            far.frame = bounds
            far.backgroundColor =
                UIColor(
                    patternImage: HalftoneTiles.tile(
                        radius: HalftoneMotion.dotRadius(field: HalftoneMotion.farField),
                        tint: tint, scale: scale)
                ).cgColor
            far.opacity = Float(HalftoneMotion.faint * strength)
            layer.addSublayer(far)
            self.far = far
        }

        for (index, tint) in resolvedTints.enumerated() {
            let center = HalftoneMotion.base(
                index: index, count: count, seed: seed, size: next.size)
            var lightMasks: [CAGradientLayer] = []
            for band in 0..<HalftoneMotion.nearBands {
                let pattern = CALayer()
                pattern.frame = bounds
                pattern.backgroundColor =
                    UIColor(
                        patternImage: HalftoneTiles.tile(
                            radius: HalftoneMotion.dotRadius(
                                field: HalftoneMotion.bandFields[band]),
                            tint: tint, scale: scale)
                    ).cgColor
                pattern.opacity = Float(strength)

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
                lightMasks.append(mask)
            }
            masks.append(lightMasks)
        }
        CATransaction.commit()
        restart()
    }

    func setOffset(_ offset: CGFloat) {
        guard offset != self.offset else { return }
        self.offset = offset
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for index in glows.indices {
            for sublayer in masks[index] + [glows[index]] {
                settle(sublayer, index: index)
            }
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
        for index in glows.indices {
            for layer in masks[index] + [glows[index]] {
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
