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
            CoverDownsampler(size: target)
                .process(item: .image(image), options: Self.options(scale: 2)))

        let pixels = CGSize(
            width: result.size.width * result.scale, height: result.size.height * result.scale)
        #expect(pixels.height.rounded() == 60)
        #expect(pixels.width.rounded() == 30)
    }

    @Test
    func leavesSmallImage() throws {
        let image = try #require(UIImage(data: Self.png(width: 10, height: 20)))

        let result = CoverDownsampler(size: target)
            .process(item: .image(image), options: Self.options(scale: 1))

        #expect(result === image)
    }

    @Test
    func downsamplesBytes() throws {
        let data = Self.png(width: 400, height: 800)

        let result = try #require(
            CoverDownsampler(size: target)
                .process(item: .data(data), options: Self.options(scale: 1)))

        #expect(max(result.size.width, result.size.height) <= 30)
    }

    @Test(arguments: [CGSize(width: 120, height: 175), CGSize(width: 563, height: 700)])
    func fillsHomeSlot(slot: CGSize) throws {
        let image = try #require(UIImage(data: Self.png(width: 2400, height: 3600)))
        let needed = CGSize(width: slot.width * 3, height: slot.height * 3)

        let result = try #require(
            CoverDownsampler(size: slot, mode: .fill)
                .process(item: .image(image), options: Self.options(scale: 3)))

        let pixels = CGSize(
            width: result.size.width * result.scale, height: result.size.height * result.scale)
        #expect(pixels.width >= needed.width - 1)
        #expect(pixels.height >= needed.height - 1)
        #expect(min(pixels.width - needed.width, pixels.height - needed.height) <= 1)
    }

    @Test
    func fillsHeroSlotFromBytes() throws {
        let data = Self.png(width: 2400, height: 3600)

        let result = try #require(
            CoverDownsampler(size: CGSize(width: 563, height: 700), mode: .fill)
                .process(item: .data(data), options: Self.options(scale: 3)))

        let pixels = CGSize(
            width: result.size.width * result.scale, height: result.size.height * result.scale)
        #expect(pixels.width >= 563 * 3 - 1)
        #expect(pixels.height >= 700 * 3 - 1)
        #expect(pixels.width < 2400)
    }

    @Test
    func fillLeavesCoverWithinSlot() throws {
        let image = try #require(UIImage(data: Self.png(width: 1600, height: 2400)))

        let result = CoverDownsampler(size: CGSize(width: 563, height: 700), mode: .fill)
            .process(item: .image(image), options: Self.options(scale: 3))

        #expect(result === image)
    }

    @Test
    func fillsSavedPanelSlot() throws {
        let image = try #require(UIImage(data: Self.png(width: 2000, height: 3000)))

        let result = try #require(
            CoverDownsampler(size: CGSize(width: 374, height: 544), mode: .fill)
                .process(item: .image(image), options: Self.options(scale: 1)))

        let pixels = CGSize(
            width: result.size.width * result.scale, height: result.size.height * result.scale)
        #expect(pixels.width.rounded() <= 374)
        #expect(pixels.height.rounded() <= 561)
        #expect(pixels.width.rounded() >= 373)
        #expect(pixels.height.rounded() >= 543)
    }

    @Test
    func fillsSavedPanelSlotFromBytes() throws {
        let data = Self.png(width: 2000, height: 3000)

        let result = try #require(
            CoverDownsampler(size: CGSize(width: 374, height: 544), mode: .fill)
                .process(item: .data(data), options: Self.options(scale: 1)))

        let pixels = CGSize(
            width: result.size.width * result.scale, height: result.size.height * result.scale)
        #expect(pixels.width.rounded() <= 374)
        #expect(pixels.height.rounded() <= 561)
        #expect(pixels.width.rounded() >= 373)
        #expect(pixels.height.rounded() >= 543)
    }

    @Test(
        arguments: [CoverDownsampler.Mode.fit, .fill],
        [CGSize.zero, CGSize(width: 0, height: 544), CGSize(width: 374, height: 0)])
    func zeroSlotDecodesNothing(mode: CoverDownsampler.Mode, slot: CGSize) throws {
        let bytes = Self.png(width: 200, height: 300)
        let image = try #require(UIImage(data: bytes))
        let processor = CoverDownsampler(size: slot, mode: mode)

        #expect(processor.process(item: .image(image), options: Self.options(scale: 1)) == nil)
        #expect(processor.process(item: .data(bytes), options: Self.options(scale: 1)) == nil)
    }

    @Test
    func decodeWaitsForASize() {
        #expect(!CoverImage.Decode.fill(.zero).isReady)
        #expect(!CoverImage.Decode.fit(.zero).isReady)
        #expect(!CoverImage.Decode.fill(CGSize(width: 374, height: 0)).isReady)
        #expect(!CoverImage.Decode.fit(CGSize(width: 0, height: 544)).isReady)
        #expect(CoverImage.Decode.fill(CGSize(width: 374, height: 544)).isReady)
        #expect(CoverImage.Decode.fit(CGSize(width: 374, height: 544)).isReady)
        #expect(CoverImage.Decode.original.isReady)
    }

    @Test
    func decodeMapsToProcessor() {
        let size = CGSize(width: 20, height: 30)

        let fill = CoverDownsampler(size: size, mode: .fill).identifier
        let fit = CoverDownsampler(size: size, mode: .fit).identifier
        let original = DefaultImageProcessor.default.identifier

        #expect(CoverImage.Decode.fill(size).processor.identifier == fill)
        #expect(CoverImage.Decode.fit(size).processor.identifier == fit)
        #expect(CoverImage.Decode.original.processor.identifier == original)
    }

    @Test
    func fillHasItsOwnKey() {
        let fit = CoverDownsampler(size: target).identifier
        let fill = CoverDownsampler(size: target, mode: .fill).identifier

        #expect(fit != fill)
    }

    @Test
    func sharesKingfisherIdentifier() {
        let identifier = CoverDownsampler(size: target).identifier

        #expect(identifier == DownsamplingImageProcessor(size: target).identifier)
    }
}
