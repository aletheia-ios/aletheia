//
//  ReaderImage.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Kingfisher
import UIKit

enum ReaderImage {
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
