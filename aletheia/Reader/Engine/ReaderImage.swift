//
//  ReaderImage.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import UIKit
import Kingfisher

enum ReaderImage {
    static func options(referer: URL?, width: CGFloat) -> KingfisherOptionsInfo {
        let limit = max(width, 1) * UIScreen.main.scale

        return [
            .backgroundDecode,
            .downsamplingImageProcessor(size: CGSize(width: limit, height: limit)),
            .scaleFactor(UIScreen.main.scale),
            .requestModifier(AnyModifier.referer(referer)),
            .cacheOriginalImage
        ]
    }
}

private extension KingfisherOptionsInfoItem {
    static func downsamplingImageProcessor(size: CGSize) -> KingfisherOptionsInfoItem {
        .processor(DownsamplingImageProcessor(size: size))
    }
}
