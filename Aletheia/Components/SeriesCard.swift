//
//  SeriesCard.swift
//  Aletheia
//
//  Created by Angelo Carasig on 3/10/2026.
//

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
    var sourceID: Int64? = nil
    @ViewBuilder var caption: () -> Caption
    @ViewBuilder var footer: () -> Footer

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor

    @ScaledMetric(relativeTo: .subheadline) private var height = Layout.height

    var body: some View {
        HStack(spacing: 0) {
            CoverImage(url: cover, sourceID: sourceID, decode: .fit(Layout.cover))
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
            .foregroundStyle(
                tone == .neutral ? AnyShapeStyle(.secondary) : AnyShapeStyle(tone.text)
            )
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
