//
//  LibraryCard.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Kingfisher
import SwiftUI

struct LibraryCard: View {
    var title: String?
    var cover: URL?
    var unreadCount: Int = 0
    var activity: Activity?
    var obscured: Bool = false
    var zoom: ZoomSource?

    enum Activity {
        case queued
        case checking
    }

    @Environment(\.dimensions) private var dimensions
    @Environment(\.displayScale) private var displayScale

    @State private var unavailable = false
    @State private var slot: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Layout {
        static let coverAspect: CGFloat = 11 / 16
        static let titleLines = 2
        static let titleHeight: CGFloat = 12
        static let subtitleHeight: CGFloat = 10
        static let subtitleWidthFactor: CGFloat = 0.6
        static let placeholderOpacity: Double = 0.1
        static let badgeCap = 99
        static let scrimOpacity: Double = 0.45
        static let queuedScrimOpacity: Double = 0.3
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Cover
                .zoomSource(zoom)
            Title
        }
    }

    @ViewBuilder
    private var Cover: some View {
        Color.clear
            .aspectRatio(Layout.coverAspect, contentMode: .fit)
            .onGeometryChange(for: CGSize.self) { proxy in
                CGSize(width: proxy.size.width.rounded(), height: proxy.size.height.rounded())
            } action: {
                slot = $0
            }
            .overlay {
                if let cover {
                    if slot.width > 0 {
                        KFImage(cover)
                            .setProcessor(CoverDownsampler(size: slot))
                            .scaleFactor(displayScale)
                            .loadDiskFileSynchronously(false)
                            .backgroundDecode()
                            .resizable()
                            .placeholder { Placeholder.shimmer() }
                            .onFailure { _ in unavailable = true }
                            .fade(duration: 0.25)
                            .scaledToFill()
                            .opacity(unavailable ? 0 : 1)
                            .overlay { if unavailable { Missing } }
                            .onChange(of: cover) { unavailable = false }
                    } else {
                        Placeholder.shimmer()
                    }
                } else {
                    Placeholder
                }
            }
            .obscured(obscured)
            .overlay { Checking }
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8))
            .overlay(alignment: .topTrailing) { Unread }
            .animation(.settle, value: activity)
    }

    @ViewBuilder
    private var Checking: some View {
        switch activity {
        case .checking:
            Color.black.opacity(Layout.scrimOpacity)
                .overlay {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.title)
                        .foregroundStyle(.brand)
                        .symbolEffect(
                            .rotate, options: .repeat(.continuous), isActive: !reduceMotion)
                }
                .transition(.opacity)

        case .queued:
            Color.black.opacity(Layout.queuedScrimOpacity)
                .overlay {
                    Image(systemName: "clock")
                        .font(.title)
                        .foregroundStyle(.white.opacity(0.8))
                }
                .transition(.opacity)

        case nil:
            EmptyView()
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
                .background(.dangerVivid, in: .capsule)
                .padding(dimensions.spacing.space4)
        }
    }

    @ViewBuilder
    private var Title: some View {
        if let title {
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
            .fill(.primary.opacity(Layout.placeholderOpacity))
    }

    private var Missing: some View {
        Placeholder.overlay {
            Image(systemName: "photo")
                .font(.title3)
                .foregroundStyle(.tertiary)
        }
    }

    private func Bar(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: dimensions.radius.radius4)
            .fill(.primary.opacity(Layout.placeholderOpacity))
            .frame(height: height)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
