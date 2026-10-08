//
//  SeriesCard.swift
//  aletheia
//
//  Created by Angelo Carasig on 3/10/2026.
//

import SwiftUI

private enum Layout {
    static let titleLines = 2
    static let coverWidth: CGFloat = 108
    static let height: CGFloat = 100 * 16 / 11
    static let iconOverlap: CGFloat = -3
    static let maxIcons = 3
    static let backdropSample = CGSize(width: 40, height: 58)
    static let backdropBlur: CGFloat = 40
    static let backdropTint = 0.9
}

struct SeriesCard<Footer: View>: View {
    let title: String
    let cover: URL?
    var authors: String? = nil
    var sources: [String] = []
    var obscured: Bool = false
    var dimmed: Bool = false
    var zoom: ZoomSource?
    @ViewBuilder var footer: () -> Footer

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor

    @ScaledMetric(relativeTo: .subheadline) private var height = Layout.height

    var body: some View {
        HStack(spacing: 0) {
            CoverImage(
                url: cover,
                downsampleSize: CGSize(width: Layout.coverWidth, height: Layout.height)
            )
            .frame(width: Layout.coverWidth, height: height)
            .clipped()
            .obscured(obscured)
            .zoomSource(zoom)

            VStack(alignment: .leading, spacing: 0) {
                Header

                Spacer(minLength: dimensions.spacing.space8)

                footer()
            }
            .padding(dimensions.spacing.space12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { Backdrop }
        }
        .frame(height: height)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        .clipShape(.rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        .contentShape(.rect)
    }

    @ViewBuilder
    private var Backdrop: some View {
        if !obscured {
            CoverImage(url: cover, downsampleSize: Layout.backdropSample)
                .blur(radius: Layout.backdropBlur, opaque: false)
                .overlay(Palette.surface.opacity(Layout.backdropTint))
                .clipped()
                .accessibilityHidden(true)
        }
    }

    private var Header: some View {
        HStack(alignment: .top, spacing: dimensions.spacing.space8) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(title)
                    .font(.footnote)
                    .fontWeight(.bold)
                    .lineLimit(Layout.titleLines)
                    .foregroundStyle(dimmed ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))

                if let authors {
                    Text(authors)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            SourceStack(sources)
        }
    }

    private func SourceStack(_ slugs: [String]) -> some View {
        let shown = Array(slugs.prefix(Layout.maxIcons))
        let extra = slugs.count - shown.count
        let size =
            shown.count == Layout.maxIcons ? dimensions.size.icon16 : dimensions.size.icon20

        return VStack(spacing: dimensions.spacing.space2) {
            VStack(spacing: Layout.iconOverlap) {
                if shown.count == Layout.maxIcons {
                    Icon(shown[0], size: size)
                    HStack(spacing: Layout.iconOverlap) {
                        Icon(shown[1], size: size)
                        Icon(shown[2], size: size)
                    }
                } else {
                    HStack(spacing: Layout.iconOverlap) {
                        ForEach(shown, id: \.self) { Icon($0, size: size) }
                    }
                }
            }

            if extra > 0 {
                Text("+\(extra)")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func Icon(_ slug: String, size: CGFloat) -> some View {
        SourceIcon(compositor.registry.source(slug: slug)?.descriptor.icon, size: size)
    }
}
