//
//  SourceCard.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI
import Kingfisher

struct SourceCard: View {
    var stub: SeriesStub?
    var referer: URL?
    var match: SeriesMatch?
    var obscured: Bool = false

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let coverAspect: CGFloat = 11 / 16
        static let titleLines = 2
        static let scrimOpacity: Double = 0.55
        static let titleHeight: CGFloat = 12
        static let subtitleHeight: CGFloat = 10
        static let subtitleWidthFactor: CGFloat = 0.6
        static let blurRadius: CGFloat = 24
        static let blurScrim: Double = 0.15
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Cover
            Title
        }
    }

    @ViewBuilder
    private var Cover: some View {
        Color.clear
            .aspectRatio(Layout.coverAspect, contentMode: .fit)
            .overlay {
                if let cover = stub?.cover {
                    KFImage(cover)
                        .requestModifier(AnyModifier.referer(referer))
                        .resizable()
                        .placeholder { Placeholder.shimmer() }
                        .fade(duration: 0.25)
                        .scaledToFill()
                } else {
                    Placeholder
                }
            }
            .blur(radius: obscured ? Layout.blurRadius : 0)
            .overlay {
                if obscured {
                    Rectangle().fill(.black.opacity(Layout.blurScrim))
                }
            }
            .overlay { Badge }
            .clipShape(.rect(cornerRadius: dimensions.radius.radius12))
            .animation(.smooth(duration: 0.25), value: obscured)
    }

    @ViewBuilder
    private var Title: some View {
        if let title = stub?.title {
            Text(title)
                .font(.caption)
                .fontWeight(.medium)
                .lineLimit(Layout.titleLines, reservesSpace: true)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Bar(height: Layout.titleHeight)
                Bar(height: Layout.subtitleHeight)
                    .scaleEffect(x: Layout.subtitleWidthFactor, anchor: .leading)
            }
        }
    }

    private var Placeholder: some View {
        Rectangle()
            .fill(.primary.opacity(0.1))
    }

    private func Bar(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: dimensions.radius.radius4)
            .fill(.primary.opacity(0.1))
            .frame(height: height)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var Badge: some View {
        switch match?.outcome {
        case .inLibrary:
            Marker(systemImage: "checkmark.circle.fill", tint: .success)
        case .candidates:
            Marker(systemImage: "circle.lefthalf.filled", tint: .brand)
        case .unmatched, nil:
            EmptyView()
        }
    }

    private func Marker(systemImage: String, tint: Color) -> some View {
        Color.black.opacity(Layout.scrimOpacity)
            .overlay(alignment: .topTrailing) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .foregroundStyle(tint)
                    .padding(dimensions.spacing.space8)
            }
    }

}
