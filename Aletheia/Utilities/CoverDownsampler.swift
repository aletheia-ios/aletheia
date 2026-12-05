//
//  CoverDownsampler.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/10/2026.
//

import ImageIO
import Kingfisher
import UIKit

struct CoverDownsampler: ImageProcessor {
    enum Mode {
        case fit
        case fill
    }

    let identifier: String
    private let base: DownsamplingImageProcessor
    private let mode: Mode

    init(size: CGSize, mode: Mode = .fit) {
        base = DownsamplingImageProcessor(size: size)
        self.mode = mode
        identifier =
            switch mode {
            case .fit: base.identifier
            case .fill: "\(base.identifier).fill"
            }
    }

    func process(item: ImageProcessItem, options: KingfisherParsedOptionsInfo)
        -> KFCrossPlatformImage?
    {
        guard base.size.width > 0, base.size.height > 0 else { return nil }

        switch item {
        case .image(let image) where image.cgImage != nil:
            let pixels = CGSize(
                width: image.size.width * image.scale, height: image.size.height * image.scale)
            let ratio = ratio(for: pixels, scale: options.scaleFactor)
            guard ratio < 1 else { return image }

            return image.kf.resize(
                to: CGSize(width: image.size.width * ratio, height: image.size.height * ratio))
        case .data(let data) where mode == .fill:
            guard let pixels = Self.pixelSize(of: data) else {
                return base.process(item: item, options: options)
            }
            let ratio = ratio(for: pixels, scale: options.scaleFactor)
            guard ratio < 1 else {
                return DefaultImageProcessor.default.process(item: item, options: options)
            }

            let longest = max(pixels.width, pixels.height) * ratio / options.scaleFactor
            return KingfisherWrapper<KFCrossPlatformImage>.downsampledImage(
                data: data, to: CGSize(width: longest, height: longest), scale: options.scaleFactor)
        default:
            return base.process(item: item, options: options)
        }
    }

    private func ratio(for pixels: CGSize, scale: CGFloat) -> CGFloat {
        let slot = CGSize(width: base.size.width * scale, height: base.size.height * scale)

        return switch mode {
        case .fit: max(slot.width, slot.height) / max(pixels.width, pixels.height)
        case .fill: max(slot.width / pixels.width, slot.height / pixels.height)
        }
    }

    private static func pixelSize(of data: Data) -> CGSize? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int,
            width > 0, height > 0
        else { return nil }

        let orientation = properties[kCGImagePropertyOrientation] as? UInt32 ?? 1
        return orientation >= 5
            ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }
}
