//
//  ReaderImage.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Kingfisher
import UIKit

enum ReaderImage {
    enum Limit {
        static let floor = 96 * 1024 * 1024
        static let ceiling = 224 * 1024 * 1024
        static let page = 64 * 1024 * 1024
        static let disk: UInt = 1024 * 1024 * 1024
    }

    static let cache: ImageCache = {
        let cache = ImageCache(name: "reader")
        cache.diskStorage.config.sizeLimit = Limit.disk
        cache.diskStorage.config.expiration = .days(3)
        return cache
    }()

    static func processor(width: CGFloat, scale: CGFloat) -> PageDownsampler {
        PageDownsampler(width: max(width, 1) * max(scale, 1))
    }

    static func memoryLimit(prefetch: Int, width: CGFloat, scale: CGFloat, pages: [ReaderPage])
        -> Int
    {
        let pixels = max(width, 1) * max(scale, 1)
        let pageBytes =
            pages.map { bytes(pixels: pixels, aspect: aspect(of: $0)) }.max()
            ?? bytes(pixels: pixels, aspect: 1.5)
        let count = 2 * max(prefetch, 0) + 4
        return min(max(count * pageBytes, Limit.floor), Limit.ceiling)
    }

    private static func aspect(of page: ReaderPage) -> CGFloat {
        guard let size = page.size, size.width > 0 else { return 1.5 }
        return size.height / size.width
    }

    private static func bytes(pixels: CGFloat, aspect: CGFloat) -> Int {
        min(Int((pixels * pixels * aspect * 4).rounded()), Limit.page)
    }

    @discardableResult
    static func configure(
        prefetch: Int, width: CGFloat, scale: CGFloat, pages: [ReaderPage],
        in cache: ImageCache = cache
    ) -> Bool {
        let limit = memoryLimit(prefetch: prefetch, width: width, scale: scale, pages: pages)
        guard limit != cache.memoryStorage.config.totalCostLimit else { return false }
        cache.memoryStorage.config.totalCostLimit = limit
        return true
    }

    struct Landing: Equatable {
        var urls: [URL] = []
        var width: CGFloat = 0
        var scale: CGFloat = 1
    }

    static func release(keeping landing: Landing, in cache: ImageCache = cache) {
        let processor = processor(width: landing.width, scale: landing.scale)
        let kept: [(url: URL, image: KFCrossPlatformImage)] = landing.urls.compactMap { url in
            let options = KingfisherParsedOptionsInfo([.processor(processor)])
            guard
                let image = cache.retrieveImageInMemoryCache(forKey: url.cacheKey, options: options)
            else {
                return nil
            }
            return (url, image)
        }

        cache.clearMemoryCache()
        for page in kept {
            cache.store(
                page.image, forKey: page.url.cacheKey, processorIdentifier: processor.identifier,
                toDisk: false)
        }
        cache.cleanExpiredDiskCache(completion: nil)
    }

    static func options(
        headers: [String: String],
        width: CGFloat,
        scale: CGFloat,
        local: Bool,
        refresh: Bool = false
    ) -> KingfisherOptionsInfo {
        let scale = max(scale, 1)

        var options: KingfisherOptionsInfo = [
            .backgroundDecode,
            .processor(processor(width: width, scale: scale)),
            .scaleFactor(scale),
            .requestModifier(AnyModifier.headers(headers)),
            .targetCache(cache),
        ]
        if local { options.append(.cacheMemoryOnly) }
        if refresh { options.append(.forceRefresh) }
        return options
    }
}
