//
//  UpdateCard.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Kingfisher
import SwiftUI

struct UpdateCard: View {
    let title: String
    let cover: URL?
    let count: Int
    let latest: Date
    var obscured: Bool = false
    var zoom: ZoomSource?

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let coverAspect: CGFloat = 11 / 16
        static let coverWidth: CGFloat = 64
        static let titleLines = 2
        static let placeholderOpacity: Double = 0.1
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Cover
                .zoomSource(zoom)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(Layout.titleLines)
                    .multilineTextAlignment(.leading)

                Text("^[\(count) new chapter](inflect: true)")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(Palette.brandText)

                LiveRelativeText(date: latest)
                    .font(.caption2)
                    .foregroundStyle(.muted)
            }

            Spacer(minLength: 0)
        }
        .padding(dimensions.spacing.space12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(
            .regular.interactive(),
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
    }

    private var Cover: some View {
        Color.clear
            .aspectRatio(Layout.coverAspect, contentMode: .fit)
            .frame(width: Layout.coverWidth)
            .overlay {
                if let cover {
                    KFImage(cover)
                        .resizable()
                        .placeholder { Placeholder.shimmer() }
                        .fade(duration: 0.25)
                        .scaledToFill()
                } else {
                    Placeholder
                }
            }
            .obscured(obscured)
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8))
    }

    private var Placeholder: some View {
        Rectangle()
            .fill(.primary.opacity(Layout.placeholderOpacity))
    }
}
