//
//  ReaderImage.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Kingfisher
import UIKit

enum ReaderImage {
    static func options(
        headers: [String: String],
        width: CGFloat,
        scale: CGFloat
    ) -> KingfisherOptionsInfo {
        let scale = max(scale, 1)

        let target = max(width, 1) * scale

        return [
            .backgroundDecode,
            .processor(PageDownsampler(width: target)),
            .scaleFactor(scale),
            .requestModifier(AnyModifier.headers(headers)),
            .cacheOriginalImage,
        ]
    }
}
