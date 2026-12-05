//
//  CoverEcho.swift
//  Aletheia
//
//  Created by Angelo Carasig on 23/10/2026.
//

import Kingfisher
import SwiftUI

struct CoverEcho: View {
    let url: URL?
    let sample: CGSize

    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?

    private enum Layout {
        static let pitch: CGFloat = 6
        static let dot: CGFloat = 4.2
        static let gamma = 0.8
        static let smallest: CGFloat = 0.6
        static let opacity = 0.102
        static let fade = 0.65
    }

    var body: some View {
        Canvas { context, size in
            guard let image else { return }
            let columns = Int(size.width / Layout.pitch)
            let rows = Int(size.height / Layout.pitch)
            let levels = Self.luminance(of: image, columns: columns, rows: rows)

            var dots = Path()
            for row in 0..<rows {
                for column in 0..<columns {
                    let level = Double(levels[row * columns + column]) / 255
                    let side = Layout.dot * pow(level, Layout.gamma)
                    guard side >= Layout.smallest else { continue }

                    let center = CGPoint(
                        x: (CGFloat(column) + 0.5) * Layout.pitch,
                        y: (CGFloat(row) + 0.5) * Layout.pitch)
                    dots.addEllipse(
                        in: CGRect(
                            x: center.x - side / 2, y: center.y - side / 2, width: side,
                            height: side))
                }
            }
            context.fill(dots, with: .style(.primary))
        }
        .opacity(Layout.opacity)
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0), .init(color: .black, location: Layout.fade),
                ],
                startPoint: .leading, endPoint: .trailing)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url else {
                image = nil
                return
            }
            let result = try? await KingfisherManager.shared.retrieveImage(
                with: url,
                options: [.processor(CoverDownsampler(size: sample)), .scaleFactor(displayScale)])
            image = result?.image.cgImage
        }
    }

    private static func luminance(of image: CGImage, columns: Int, rows: Int) -> [UInt8] {
        var levels = [UInt8](repeating: 0, count: max(columns * rows, 0))
        guard columns > 0, rows > 0 else { return levels }

        let scale = max(
            CGFloat(columns) / CGFloat(image.width), CGFloat(rows) / CGFloat(image.height))
        let width = CGFloat(image.width) * scale
        let height = CGFloat(image.height) * scale

        levels.withUnsafeMutableBytes { buffer in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: columns, height: rows, bitsPerComponent: 8,
                    bytesPerRow: columns, space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return }
            context.interpolationQuality = .medium
            context.draw(
                image,
                in: CGRect(
                    x: (CGFloat(columns) - width) / 2, y: (CGFloat(rows) - height) / 2,
                    width: width, height: height))
        }
        return levels
    }
}
