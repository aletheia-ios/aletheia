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

    static func options(
        headers: [String: String],
        width: CGFloat,
        scale: CGFloat,
        refresh: Bool = false
    ) -> KingfisherOptionsInfo {
        let scale = max(scale, 1)

        let target = max(width, 1) * scale

        var options: KingfisherOptionsInfo = [
            .backgroundDecode,
            .processor(PageDownsampler(width: target)),
            .scaleFactor(scale),
            .requestModifier(AnyModifier.headers(headers)),
        ]
        if refresh { options.append(.forceRefresh) }
        return options
    }
}
