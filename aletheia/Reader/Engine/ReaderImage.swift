//
//  ReaderImage.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import UIKit
import Kingfisher

enum ReaderImage {
    static func options(
        headers: [String: String],
        width: CGFloat,
        scale: CGFloat
    ) -> KingfisherOptionsInfo {
        let scale = max(scale, 1)

        let limit = max(width, 1)

        return [
            .backgroundDecode,
            .downsamplingImageProcessor(size: CGSize(width: limit, height: limit)),
            .scaleFactor(scale),
            .requestModifier(AnyModifier.headers(headers)),
            .cacheOriginalImage
        ]
    }
}

private extension KingfisherOptionsInfoItem {
    static func downsamplingImageProcessor(size: CGSize) -> KingfisherOptionsInfoItem {
        .processor(DownsamplingImageProcessor(size: size))
    }
}
