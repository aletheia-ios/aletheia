//
//  CoverDownsamplerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 12/10/2026.
//

import Kingfisher
import Testing
import UIKit
@testable import Aletheia

@Suite("CoverDownsampler")
struct CoverDownsamplerTests {
    private let target = CGSize(width: 20, height: 30)

    private static func png(width: CGFloat, height: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
            .pngData { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
    }

    private static func options(scale: CGFloat) -> KingfisherParsedOptionsInfo {
        KingfisherParsedOptionsInfo([.scaleFactor(scale)])
    }

    @Test
    func shrinksDecodedImage() throws {
        let image = try #require(UIImage(data: Self.png(width: 400, height: 800)))

        let result = try #require(
            CoverDownsampler(size: target).process(item: .image(image), options: Self.options(scale: 2)))

        let pixels = CGSize(
            width: result.size.width * result.scale, height: result.size.height * result.scale)
        #expect(pixels.height.rounded() == 60)
        #expect(pixels.width.rounded() == 30)
    }

    @Test
    func leavesSmallImage() throws {
        let image = try #require(UIImage(data: Self.png(width: 10, height: 20)))

        let result = CoverDownsampler(size: target).process(item: .image(image), options: Self.options(scale: 1))

        #expect(result === image)
    }

    @Test
    func downsamplesBytes() throws {
        let data = Self.png(width: 400, height: 800)

        let result = try #require(
            CoverDownsampler(size: target).process(item: .data(data), options: Self.options(scale: 1)))

        #expect(max(result.size.width, result.size.height) <= 30)
    }

    @Test(arguments: [CGSize(width: 120, height: 175), CGSize(width: 402, height: 480)])
    func fitsHomeSlot(slot: CGSize) throws {
        let image = try #require(UIImage(data: Self.png(width: 1600, height: 2400)))

        let result = try #require(
            CoverDownsampler(size: slot).process(item: .image(image), options: Self.options(scale: 3)))

        let pixels = max(result.size.width, result.size.height) * result.scale
        #expect(pixels <= max(slot.width, slot.height) * 3 + 1)
        #expect(pixels < 2400)
    }

    @Test
    func sharesKingfisherIdentifier() {
        let identifier = CoverDownsampler(size: target).identifier

        #expect(identifier == DownsamplingImageProcessor(size: target).identifier)
    }
}
