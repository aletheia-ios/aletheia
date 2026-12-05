//
//  CoverPalette.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import CoreGraphics
import SwiftUI

enum CoverPalette {
    struct Swatch: Equatable, Sendable {
        let hue: Double
        let saturation: Double
        let brightness: Double

        var color: Color { Color(hue: hue, saturation: saturation, brightness: brightness) }

        var prefersDarkText: Bool {
            let (red, green, blue) = CoverPalette.rgb(
                hue: hue, saturation: saturation, brightness: brightness)
            return 0.2126 * red + 0.7152 * green + 0.0722 * blue > Tune.darkText
        }
    }

    private enum Tune {
        static let side = 32
        static let bins = 18
        static let separation = 2
        static let minimumSaturation = 0.25
        static let minimumBrightness = 0.2
        static let floorSaturation = 0.45
        static let brightnessRange = 0.42...0.85
        static let darkText = 0.6
    }

    static func swatches(from image: CGImage, limit: Int = 4) -> [Swatch] {
        let side = Tune.side
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                    bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return [] }

        var weights = Array(repeating: 0.0, count: Tune.bins)
        var sums = Array(repeating: (red: 0.0, green: 0.0, blue: 0.0), count: Tune.bins)

        for offset in stride(from: 0, to: pixels.count, by: 4) {
            let red = Double(pixels[offset]) / 255
            let green = Double(pixels[offset + 1]) / 255
            let blue = Double(pixels[offset + 2]) / 255
            let (hue, saturation, brightness) = hsb(red: red, green: green, blue: blue)
            guard saturation >= Tune.minimumSaturation, brightness >= Tune.minimumBrightness else {
                continue
            }

            let bin = Int(hue * Double(Tune.bins)) % Tune.bins
            let weight = saturation * brightness
            weights[bin] += weight
            sums[bin].red += red * weight
            sums[bin].green += green * weight
            sums[bin].blue += blue * weight
        }

        var chosen: [Int] = []
        for bin in weights.indices.filter({ weights[$0] > 0 }).sorted(by: {
            weights[$0] > weights[$1]
        }) {
            guard chosen.count < limit else { break }
            let apart = chosen.allSatisfy { other in
                let distance = abs(other - bin)
                return min(distance, Tune.bins - distance) >= Tune.separation
            }
            if apart { chosen.append(bin) }
        }

        return chosen.map { bin in
            let weight = weights[bin]
            let (hue, saturation, brightness) = hsb(
                red: sums[bin].red / weight, green: sums[bin].green / weight,
                blue: sums[bin].blue / weight)
            return Swatch(
                hue: hue,
                saturation: max(saturation, Tune.floorSaturation),
                brightness: min(
                    max(brightness, Tune.brightnessRange.lowerBound),
                    Tune.brightnessRange.upperBound))
        }
    }

    static func hsb(red: Double, green: Double, blue: Double) -> (Double, Double, Double) {
        let high = max(red, green, blue)
        let low = min(red, green, blue)
        let delta = high - low
        guard delta > 0 else { return (0, 0, high) }

        var hue: Double
        switch high {
        case red: hue = (green - blue) / delta
        case green: hue = (blue - red) / delta + 2
        default: hue = (red - green) / delta + 4
        }
        hue /= 6
        if hue < 0 { hue += 1 }
        return (hue, delta / high, high)
    }

    static func rgb(hue: Double, saturation: Double, brightness: Double) -> (Double, Double, Double)
    {
        let sector = hue * 6
        let chroma = brightness * saturation
        let x = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let base = brightness - chroma

        let (red, green, blue): (Double, Double, Double) =
            switch Int(sector) % 6 {
            case 0: (chroma, x, 0)
            case 1: (x, chroma, 0)
            case 2: (0, chroma, x)
            case 3: (0, x, chroma)
            case 4: (x, 0, chroma)
            default: (chroma, 0, x)
            }
        return (red + base, green + base, blue + base)
    }
}
