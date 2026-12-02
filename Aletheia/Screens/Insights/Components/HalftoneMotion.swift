//
//  HalftoneMotion.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/12/2026.
//

import UIKit

enum HalftoneMotion {
    static let spacing: CGFloat = 9
    static let floor: CGFloat = 0.16
    static let swell: CGFloat = 0.74
    static let faint: Double = 0.3
    static let glowReach: CGFloat = 1.6
    static let glowOpacity: Double = 0.28
    static let parallax: CGFloat = 0.3
    static let radius: CGFloat = 0.42
    static let edge: CGFloat = 0.1
    static let wander: CGFloat = 0.06
    static let limit = 3
    static let drift: CGFloat = 0.18
    static let driftXRate: Double = 0.35
    static let driftYRate: Double = 0.28
    static let reach: CGFloat = 3
    static let soft: CGFloat = 0.5
    static let keyframes = 60
    static let frameRate = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)

    static let fields: [Double] = [1, 0.75, 0.5, 0.28, 0]
    static let bandFields: [Double] = [0.875, 0.625, 0.39, 0.14]
    static var bands: Int { bandFields.count }

    static func isRunning(reduceMotion: Bool, onScreen: Bool) -> Bool {
        !reduceMotion && onScreen
    }

    static func phase(index: Int, seed: Int) -> Double {
        Double(index) * 2.1 + Double(seed) * 1.7
    }

    static func lightRadius(size: CGSize) -> CGFloat {
        size.width * radius
    }

    static func base(index: Int, count: Int, seed: Int, size: CGSize) -> CGPoint {
        let anchor =
            count > 1 ? edge + (1 - edge * 2) * CGFloat(index) / CGFloat(count - 1) : edge
        return CGPoint(
            x: size.width * ((index + seed).isMultiple(of: 2) ? 0.3 : 0.72),
            y: size.height * anchor)
    }

    static func driftX(index: Int, seed: Int, size: CGSize, time: Double) -> CGFloat {
        size.width * drift * CGFloat(sin(time * driftXRate + phase(index: index, seed: seed)))
    }

    static func driftY(index: Int, seed: Int, size: CGSize, time: Double) -> CGFloat {
        size.height * wander * CGFloat(cos(time * driftYRate + phase(index: index, seed: seed)))
    }

    static func center(
        index: Int, count: Int, seed: Int, size: CGSize, time: Double, offset: CGFloat
    ) -> CGPoint {
        let origin = base(index: index, count: count, seed: seed, size: size)
        return CGPoint(
            x: origin.x + driftX(index: index, seed: seed, size: size, time: time),
            y: origin.y + driftY(index: index, seed: seed, size: size, time: time) - offset * parallax)
    }

    static var driftXPeriod: TimeInterval { 2 * .pi / driftXRate }
    static var driftYPeriod: TimeInterval { 2 * .pi / driftYRate }

    static func distance(field: Double, radius: CGFloat) -> CGFloat {
        field > 0 ? radius * CGFloat(sqrt(-log(field))) : radius * reach
    }

    static func edges(radius: CGFloat) -> [CGFloat] {
        fields.map { distance(field: $0, radius: radius) }
    }

    static func ramp(boundary i: Int, edges e: [CGFloat]) -> CGFloat {
        soft * min(e[i] - e[i - 1], e[i + 1] - e[i])
    }

    static func dotRadius(field: Double) -> CGFloat {
        spacing * 0.5 * (floor + swell * CGFloat(field))
    }

    static func bandOpacity(band: Int) -> Double {
        band == bands - 1 ? faint : 1
    }

    struct Stop: Equatable {
        let location: CGFloat
        let alpha: CGFloat
    }

    struct BandMask: Equatable {
        let radius: CGFloat
        let stops: [Stop]
    }

    static func mask(band j: Int, radius r: CGFloat) -> BandMask {
        let e = edges(radius: r)
        switch j {
        case 0:
            let s = ramp(boundary: 1, edges: e)
            let R = e[1] + s
            return BandMask(
                radius: R,
                stops: [
                    Stop(location: 0, alpha: 1),
                    Stop(location: (e[1] - s) / R, alpha: 1),
                    Stop(location: 1, alpha: 0),
                ])
        case 1, 2:
            let a = ramp(boundary: j, edges: e)
            let b = ramp(boundary: j + 1, edges: e)
            let R = e[j + 1] + b
            return BandMask(
                radius: R,
                stops: [
                    Stop(location: 0, alpha: 0),
                    Stop(location: (e[j] - a) / R, alpha: 0),
                    Stop(location: (e[j] + a) / R, alpha: 1),
                    Stop(location: (e[j + 1] - b) / R, alpha: 1),
                    Stop(location: 1, alpha: 0),
                ])
        default:
            let a = ramp(boundary: 3, edges: e)
            let R = e[4]
            return BandMask(
                radius: R,
                stops: [
                    Stop(location: 0, alpha: 0),
                    Stop(location: (e[3] - a) / R, alpha: 0),
                    Stop(location: (e[3] + a) / R, alpha: 1),
                    Stop(location: 1, alpha: 0),
                ])
        }
    }

    static func driftAnimations(
        index: Int, seed: Int, size: CGSize, now: TimeInterval
    ) -> [String: CAKeyframeAnimation] {
        let x = CAKeyframeAnimation(keyPath: "transform.translation.x")
        x.values = (0...keyframes).map { k in
            driftX(index: index, seed: seed, size: size, time: driftXPeriod * Double(k) / Double(keyframes))
        }
        x.duration = driftXPeriod
        x.timeOffset = now.truncatingRemainder(dividingBy: driftXPeriod)
        x.isAdditive = true
        x.repeatCount = .infinity
        x.isRemovedOnCompletion = false
        x.preferredFrameRateRange = frameRate

        let y = CAKeyframeAnimation(keyPath: "transform.translation.y")
        y.values = (0...keyframes).map { k in
            driftY(index: index, seed: seed, size: size, time: driftYPeriod * Double(k) / Double(keyframes))
        }
        y.duration = driftYPeriod
        y.timeOffset = now.truncatingRemainder(dividingBy: driftYPeriod)
        y.isAdditive = true
        y.repeatCount = .infinity
        y.isRemovedOnCompletion = false
        y.preferredFrameRateRange = frameRate

        return ["driftX": x, "driftY": y]
    }
}

struct HalftoneTint: Hashable {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat
    let alpha: CGFloat

    init(_ color: UIColor) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    var color: UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}

@MainActor
enum HalftoneTiles {
    private struct Key: Hashable {
        let radius: CGFloat
        let tint: HalftoneTint
        let scale: CGFloat
    }

    private static var cache: [Key: UIImage] = [:]

    static func tile(radius: CGFloat, tint: HalftoneTint, scale: CGFloat) -> UIImage {
        let key = Key(radius: radius, tint: tint, scale: scale)
        if let cached = cache[key] {
            return cached
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let side = HalftoneMotion.spacing
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            tint.color.setFill()
            UIBezierPath(
                ovalIn: CGRect(
                    x: side / 2 - radius, y: side / 2 - radius, width: radius * 2, height: radius * 2)
            ).fill()
        }
        cache[key] = image
        return image
    }
}
