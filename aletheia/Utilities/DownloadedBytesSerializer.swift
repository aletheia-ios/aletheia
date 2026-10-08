//
//  DownloadedBytesSerializer.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Kingfisher
import UIKit

struct DownloadedBytesSerializer: CacheSerializer {
    func data(with image: KFCrossPlatformImage, original: Data?) -> Data? {
        original
    }

    func image(with data: Data, options: KingfisherParsedOptionsInfo) -> KFCrossPlatformImage? {
        options.processor.process(item: .data(data), options: options)
    }
}
