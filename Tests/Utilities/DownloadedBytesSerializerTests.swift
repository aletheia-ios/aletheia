//
//  DownloadedBytesSerializerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Kingfisher
import Testing
import UIKit

@testable import Aletheia

@Suite("DownloadedBytesSerializer")
struct DownloadedBytesSerializerTests {
    private let serializer = DownloadedBytesSerializer()

    private static func png(width: CGFloat, height: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
            .pngData { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
    }

    @Test
    func writesDownloadedBytes() throws {
        let original = Self.png(width: 40, height: 80)
        let image = try #require(UIImage(data: original))

        let data = serializer.data(with: image, original: original)

        #expect(data == original)
    }

    @Test
    func skipsWithoutBytes() throws {
        let image = try #require(UIImage(data: Self.png(width: 40, height: 80)))

        let data = serializer.data(with: image, original: nil)

        #expect(data == nil)
    }

    @Test
    func reprocessesOnRead() throws {
        let options = KingfisherParsedOptionsInfo([
            .processor(DownsamplingImageProcessor(size: CGSize(width: 20, height: 20))),
            .scaleFactor(1),
        ])

        let image = try #require(
            serializer.image(with: Self.png(width: 400, height: 800), options: options))

        #expect(max(image.size.width, image.size.height) <= 20)
    }
}
