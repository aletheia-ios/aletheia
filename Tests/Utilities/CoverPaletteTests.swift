//
//  CoverPaletteTests.swift
//  Tests
//
//  Created by Angelo Carasig on 9/10/2026.
//

import CoreGraphics
import Testing

@testable import Aletheia

@Suite("CoverPalette")
struct CoverPaletteTests {

    private static let side = 32

    private static func image(_ colour: (Int) -> (UInt8, UInt8, UInt8)) throws -> CGImage {
        let context = try #require(
            CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let pixels = try #require(
            context.data?.bindMemory(to: UInt8.self, capacity: side * side * 4))
        for row in 0..<side {
            for column in 0..<side {
                let (red, green, blue) = colour(row)
                let offset = (row * side + column) * 4
                pixels[offset] = red
                pixels[offset + 1] = green
                pixels[offset + 2] = blue
                pixels[offset + 3] = 255
            }
        }
        return try #require(context.makeImage())
    }

    @Test
    func solid() throws {
        let image = try Self.image { _ in (0, 0, 255) }

        let swatches = CoverPalette.swatches(from: image)

        #expect(swatches.count == 1)
        #expect(abs((swatches.first?.hue ?? 0) - 2.0 / 3.0) < 0.01)
    }

    @Test
    func grey() throws {
        let image = try Self.image { _ in (128, 128, 128) }

        let swatches = CoverPalette.swatches(from: image)

        #expect(swatches.isEmpty)
    }

    @Test
    func ordered() throws {
        let image = try Self.image { row in row < 24 ? (230, 20, 20) : (20, 20, 230) }

        let swatches = CoverPalette.swatches(from: image)

        #expect(swatches.count == 2)
        #expect((swatches.first?.hue ?? 1) < 0.05)
        #expect(abs((swatches.last?.hue ?? 0) - 2.0 / 3.0) < 0.01)
    }

    @Test
    func separated() throws {
        let image = try Self.image { row in row < 20 ? (230, 20, 20) : (230, 130, 20) }

        let swatches = CoverPalette.swatches(from: image)

        #expect(swatches.count == 1)
        #expect((swatches.first?.hue ?? 1) < 0.05)
    }

    @Test
    func clamped() throws {
        let image = try Self.image { _ in (90, 60, 50) }

        let swatch = try #require(CoverPalette.swatches(from: image).first)

        #expect(swatch.saturation >= 0.45)
        #expect(swatch.brightness >= 0.42)
    }

    @Test
    func darkText() {
        let yellow = CoverPalette.Swatch(hue: 1.0 / 6.0, saturation: 0.8, brightness: 0.85)
        let blue = CoverPalette.Swatch(hue: 2.0 / 3.0, saturation: 0.8, brightness: 0.6)

        #expect(yellow.prefersDarkText)
        #expect(!blue.prefersDarkText)
    }

    @Test
    func roundTrip() {
        let (red, green, blue) = (0.8, 0.3, 0.5)

        let (hue, saturation, brightness) = CoverPalette.hsb(red: red, green: green, blue: blue)
        let back = CoverPalette.rgb(hue: hue, saturation: saturation, brightness: brightness)

        #expect(abs(back.0 - red) < 0.0001)
        #expect(abs(back.1 - green) < 0.0001)
        #expect(abs(back.2 - blue) < 0.0001)
    }
}
