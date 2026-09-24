//
//  PageDownsamplerTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 24/9/2026.
//

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import aletheia

@Suite("PageDownsampler")
struct PageDownsamplerTests {

    @Test(arguments: [
            (UInt32(1), CGSize(width: 40, height: 100)),
            (UInt32(6), CGSize(width: 100, height: 40)),
        ])
    func displayedSize(orientation: UInt32, expected: CGSize) throws {
        let data = try Self.jpeg(width: 40, height: 100, orientation: orientation)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))

        let size = PageDownsampler.displayedSize(of: source)

        #expect(size == expected)
    }

    @Test
    func displayedSizeOfFile() throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "\(UUID().uuidString).jpg")
        try Self.jpeg(width: 30, height: 90, orientation: 1).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        let size = PageDownsampler.displayedSize(of: file)

        #expect(size == CGSize(width: 30, height: 90))
    }

    @Test
    func displayedSizeOfNonImage() throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "\(UUID().uuidString).jpg")
        try Data("not an image".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        let size = PageDownsampler.displayedSize(of: file)

        #expect(size == nil)
    }

    private static func jpeg(width: Int, height: Int, orientation: UInt32) throws -> Data {
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let image = try #require(context.makeImage())

        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(
            destination, image, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
