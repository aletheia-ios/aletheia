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

    static func memoryLimit(prefetch: Int, width: CGFloat, scale: CGFloat) -> Int {
        let pixels = max(width, 1) * max(scale, 1)
        let pageBytes = Int(pixels * pixels * 1.5 * 4)
        let pages = 2 * max(prefetch, 0) + 4
        return min(max(pages * pageBytes, Limit.floor), Limit.ceiling)
    }

    static func configure(prefetch: Int, width: CGFloat, scale: CGFloat) {
        cache.memoryStorage.config.totalCostLimit = memoryLimit(prefetch: prefetch, width: width, scale: scale)
    }

    static func options(
        for url: URL,
        headers: [String: String],
        width: CGFloat,
        scale: CGFloat,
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
        if url.isFileURL { options.append(.cacheMemoryOnly) }
        if refresh { options.append(.forceRefresh) }
        return options
    }
}
