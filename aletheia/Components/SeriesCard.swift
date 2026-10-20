//
//  SeriesCard.swift
//  aletheia
//
//  Created by Angelo Carasig on 3/10/2026.
//

import Kingfisher
import SwiftUI

private enum Layout {
    static let titleLines = 2
    static let coverWidth: CGFloat = 96
    static let height: CGFloat = 130
    static let cover = CGSize(width: coverWidth, height: height)
    static let echoWidth: CGFloat = 0.48
}

struct SeriesCard<Caption: View, Footer: View>: View {
    let title: String
    let cover: URL?
    var authors: String? = nil
    var sources: [String] = []
    var obscured: Bool = false
    var dimmed: Bool = false
    var zoom: ZoomSource?
    @ViewBuilder var caption: () -> Caption
    @ViewBuilder var footer: () -> Footer

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor

    @ScaledMetric(relativeTo: .subheadline) private var height = Layout.height

    var body: some View {
        HStack(spacing: 0) {
            CoverImage(url: cover, downsampleSize: Layout.cover)
                .frame(width: Layout.coverWidth, height: height)
                .clipped()
                .obscured(obscured)
                .zoomSource(zoom)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                HStack(spacing: dimensions.spacing.space4) {
                    caption()

                    if let source = sources.first {
                        Spacer(minLength: 0)

                        SourceIcon(
                            compositor.registry.source(slug: source)?.descriptor.icon,
                            size: dimensions.size.icon16)
                    }
                }

                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(Layout.titleLines)
                    .foregroundStyle(dimmed ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                    .layoutPriority(1)

                if let authors {
                    Text(authors)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: dimensions.spacing.space4)

                footer()
            }
            .padding(dimensions.spacing.space12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: height)
        .background {
            ZStack {
                Palette.surface
                if !obscured {
                    GeometryReader { geometry in
                        CoverEcho(url: cover, sample: Layout.cover)
                            .frame(width: geometry.size.width * Layout.echoWidth)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
        .clipShape(.rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        .contentShape(.rect)
    }
}

struct CardTag: View {
    let text: Text
    var tone: Palette.Tone = .neutral
    var uppercase = true

    @Environment(\.dimensions) private var dimensions

    init(_ text: Text, tone: Palette.Tone = .neutral, uppercase: Bool = true) {
        self.text = text
        self.tone = tone
        self.uppercase = uppercase
    }

    var body: some View {
        text
            .textCase(tone != .neutral && uppercase ? .uppercase : nil)
            .font(.caption2)
            .fontWeight(tone == .neutral ? .semibold : .bold)
            .foregroundStyle(tone == .neutral ? AnyShapeStyle(.secondary) : AnyShapeStyle(tone.text))
            .lineLimit(1)
            .padding(.horizontal, dimensions.spacing.space8)
            .padding(.vertical, dimensions.spacing.space2)
            .background(tone == .neutral ? Palette.raised : tone.subtle, in: .capsule)
    }
}

extension View {
    func cardCount() -> some View {
        font(.caption)
            .fontWeight(.semibold)
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }
}

private struct CoverEcho: View {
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

            for row in 0..<rows {
                for column in 0..<columns {
                    let level = Double(levels[row * columns + column]) / 255
                    let side = Layout.dot * pow(level, Layout.gamma)
                    guard side >= Layout.smallest else { continue }

                    let center = CGPoint(
                        x: (CGFloat(column) + 0.5) * Layout.pitch, y: (CGFloat(row) + 0.5) * Layout.pitch)
                    let dot = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
                    context.fill(Path(ellipseIn: dot), with: .style(.primary))
                }
            }
        }
        .opacity(Layout.opacity)
        .mask {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black, location: Layout.fade)],
                startPoint: .leading, endPoint: .trailing)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url else { return image = nil }
            let result = try? await KingfisherManager.shared.retrieveImage(
                with: url, options: [.processor(CoverDownsampler(size: sample)), .scaleFactor(displayScale)])
            image = result?.image.cgImage
        }
    }

    private static func luminance(of image: CGImage, columns: Int, rows: Int) -> [UInt8] {
        var levels = [UInt8](repeating: 0, count: max(columns * rows, 0))
        guard columns > 0, rows > 0 else { return levels }

        let scale = max(CGFloat(columns) / CGFloat(image.width), CGFloat(rows) / CGFloat(image.height))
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
