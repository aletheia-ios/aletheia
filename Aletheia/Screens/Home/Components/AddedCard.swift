//
//  AddedCard.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Kingfisher
import SwiftUI

struct AddedCard: View {
    let title: String?
    let cover: URL?
    let sourceID: Int64?
    let unreadCount: Int
    let addedDate: Date?
    var obscured: Bool = false

    var zoom: ZoomSource?

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor
    @Environment(\.displayScale) private var displayScale
    @State private var slot: CGSize = .zero

    private enum Layout {
        static let coverAspect: CGFloat = 11 / 16
        static let placeholderOpacity: Double = 0.1
        static let badgeCap = 99
        static let titleHeight: CGFloat = 12
        static let subtitleHeight: CGFloat = 10
        static let subtitleWidthFactor: CGFloat = 0.6
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Cover
                .zoomSource(zoom)
            Caption
        }
    }

    private var Cover: some View {
        Color.clear
            .aspectRatio(Layout.coverAspect, contentMode: .fit)
            .onGeometryChange(for: CGSize.self) { proxy in
                CGSize(width: proxy.size.width.rounded(), height: proxy.size.height.rounded())
            } action: {
                slot = $0
            }
            .overlay {
                if let cover, slot.width > 0 {
                    KFImage(cover)
                        .requestModifier(AnyModifier.cover(slug: nil, sourceID: sourceID, registry: compositor.registry))
                        .setProcessor(CoverDownsampler(size: slot, mode: .fill))
                        .scaleFactor(displayScale)
                        .loadDiskFileSynchronously(false)
                        .backgroundDecode()
                        .resizable()
                        .placeholder { Placeholder.shimmer() }
                        .fade(duration: 0.25)
                        .scaledToFill()
                } else if cover != nil {
                    Placeholder.shimmer()
                } else {
                    Placeholder
                }
            }
            .obscured(obscured)
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8))
            .overlay(alignment: .topTrailing) { Unread }
    }

    @ViewBuilder
    private var Caption: some View {
        if let title {
            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)

                if let addedDate {
                    Text("Added \(addedDate.formatted(.relative(presentation: .named)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Bar(height: Layout.titleHeight)
                Bar(height: Layout.subtitleHeight)
                    .scaleEffect(x: Layout.subtitleWidthFactor, anchor: .leading)
            }
        }
    }

    @ViewBuilder
    private var Unread: some View {
        if unreadCount > 0 {
            Text(unreadCount > Layout.badgeCap ? "\(Layout.badgeCap)+" : "\(unreadCount)")
                .font(.caption2)
                .fontWeight(.bold)
                .foregroundStyle(.onBrand)
                .padding(.horizontal, dimensions.spacing.space8)
                .padding(.vertical, dimensions.spacing.space2)
                .background(.danger, in: .capsule)
                .padding(dimensions.spacing.space8)
        }
    }

    private var Placeholder: some View {
        Rectangle().fill(.primary.opacity(Layout.placeholderOpacity))
    }

    private func Bar(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: dimensions.radius.radius4)
            .fill(.primary.opacity(Layout.placeholderOpacity))
            .frame(height: height)
    }
}
