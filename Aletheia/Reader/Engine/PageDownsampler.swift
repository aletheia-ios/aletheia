//
//  PageDownsampler.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import ImageIO
import Kingfisher
import UIKit

struct PageDownsampler: ImageProcessor {
    let identifier: String

    private let width: CGFloat
    private let cap: CGFloat

    static var texture: CGFloat { Limit.texture }

    private enum Limit {
        static let texture: CGFloat = 16384
        static let budget: CGFloat = 64 * 1024 * 1024
        static let bytesPerPixel: CGFloat = 4
    }

    init(width: CGFloat) {
        let width = max(1, width.rounded())
        self.width = width
        self.cap = min(
            Limit.texture,
            (Limit.budget / (width * Limit.bytesPerPixel)).rounded(.down)
        )
        self.identifier = "moe.aletheia.page-downsample.v2(\(Int(width)),\(Int(self.cap)))"
    }

    func process(item: ImageProcessItem, options: KingfisherParsedOptionsInfo)
        -> KFCrossPlatformImage?
    {
        switch item {
        case .image(let image):
            return image
        case .data(let data):
            return downsample(data, scale: options.scaleFactor)
        }
    }

    private func downsample(_ data: Data, scale: CGFloat) -> KFCrossPlatformImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
            return nil
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize(of: source),
        ]

        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else {
            return nil
        }
        return UIImage(cgImage: image, scale: scale, orientation: .up)
    }

    private func maxPixelSize(of source: CGImageSource) -> CGFloat {
        guard let size = Self.displayedSize(of: source) else { return width }

        let longSide = max(width, width * (size.height / size.width))
        return min(longSide, cap)
    }

    static func displayedSize(of source: CGImageSource) -> CGSize? {
        guard
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let encodedWidth = properties[kCGImagePropertyPixelWidth] as? CGFloat,
            let encodedHeight = properties[kCGImagePropertyPixelHeight] as? CGFloat,
            encodedWidth > 0, encodedHeight > 0
        else { return nil }

        let orientation = properties[kCGImagePropertyOrientation] as? UInt32 ?? 1
        return (5...8).contains(orientation)
            ? CGSize(width: encodedHeight, height: encodedWidth)
            : CGSize(width: encodedWidth, height: encodedHeight)
    }

    static func displayedSize(of file: URL) -> CGSize? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        return CGImageSourceCreateWithURL(file as CFURL, options).flatMap { displayedSize(of: $0) }
    }
}
