//
//  CoverDownsampler.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/10/2026.
//

import Kingfisher
import UIKit

struct CoverDownsampler: ImageProcessor {
    let identifier: String
    private let base: DownsamplingImageProcessor

    init(size: CGSize) {
        base = DownsamplingImageProcessor(size: size)
        identifier = base.identifier
    }

    func process(item: ImageProcessItem, options: KingfisherParsedOptionsInfo) -> KFCrossPlatformImage? {
        switch item {
        case .image(let image) where image.cgImage != nil:
            let limit = max(base.size.width, base.size.height) * options.scaleFactor
            let longest = max(image.size.width, image.size.height) * image.scale
            guard longest > limit else { return image }

            let ratio = limit / longest
            return image.kf.resize(
                to: CGSize(width: image.size.width * ratio, height: image.size.height * ratio))
        default:
            return base.process(item: item, options: options)
        }
    }
}
