//
//  ImageCacheLimitTests.swift
//  Tests
//
//  Created by Angelo Carasig on 15/11/2026.
//

import Kingfisher
import Testing
import UIKit

@testable import Aletheia

@Suite("ImageCacheLimit")
struct ImageCacheLimitTests {

    @Test
    func capsMemoryCache() {
        AletheiaApp.configureImageCache()

        #expect(ImageCache.default.memoryStorage.config.totalCostLimit == 48 * 1024 * 1024)
    }

    static let readerCaps: [(prefetch: Int, expected: Int)] = [
        (1, 96 * 1024 * 1024),
        (3, 96 * 1024 * 1024),
        (6, 159_753_600),
        (10, 224 * 1024 * 1024),
    ]

    @Test(arguments: readerCaps)
    func readerCap(prefetch: Int, expected: Int) {
        #expect(
            ReaderImage.memoryLimit(prefetch: prefetch, width: 430, scale: 3, pages: []) == expected
        )
    }

    @Test
    func webtoonCap() {
        let pages = webtoonPages(height: 4000)

        #expect(
            ReaderImage.memoryLimit(prefetch: 3, width: 393, scale: 3, pages: pages) == 188_640_000)
    }

    @Test
    func tallPageCappedAtBudget() {
        let pages = webtoonPages(height: 20000)

        #expect(
            ReaderImage.memoryLimit(prefetch: 3, width: 393, scale: 3, pages: pages) == 224 * 1024
                * 1024)
    }

    @Test
    func readerConfigureSetsCap() {
        let cache = ImageCache(name: "configure-\(UUID().uuidString)")
        ReaderImage.configure(prefetch: 6, width: 430, scale: 3, pages: [], in: cache)

        #expect(cache.memoryStorage.config.totalCostLimit == 159_753_600)
    }

    @Test
    func configureWritesOnlyOnChange() {
        let cache = ImageCache(name: "configure-\(UUID().uuidString)")

        #expect(ReaderImage.configure(prefetch: 6, width: 430, scale: 3, pages: [], in: cache))
        #expect(cache.memoryStorage.config.totalCostLimit == 159_753_600)
        #expect(!ReaderImage.configure(prefetch: 6, width: 430, scale: 3, pages: [], in: cache))
        #expect(ReaderImage.configure(prefetch: 10, width: 430, scale: 3, pages: [], in: cache))
    }

    private func webtoonPages(height: CGFloat) -> [ReaderPage] {
        (0..<10).map { index in
            ReaderPage(
                chapter: 1, index: index, url: URL(string: "https://example.com/\(index).png")!,
                size: CGSize(width: 1179, height: height))
        }
    }

    @Test
    func readerDisk() {
        #expect(ReaderImage.cache.diskStorage.config.sizeLimit == 1024 * 1024 * 1024)
        #expect(
            {
                if case .days(3) = ReaderImage.cache.diskStorage.config.expiration { return true }
                return false
            }())
    }

    @Test
    func costIsPixelBytes() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100), format: format)
            .image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
            }

        #expect(image.cacheCost == 40_000)
    }
}
