//
//  InsightsHalftone.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import SwiftUI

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
