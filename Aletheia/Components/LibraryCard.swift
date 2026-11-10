//
//  LibraryCard.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Kingfisher
import SwiftUI

struct LibraryCard: View {
    var title: String?
    var cover: URL?
    var sourceID: Int64?
    var unreadCount: Int = 0
    var activity: Activity?
    var selected: Bool?
    var obscured: Bool = false
    var zoom: ZoomSource?

    enum Activity {
        case queued
        case checking
    }

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor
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
        static let scrimOpacity: Double = 0.65
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Cover
                .zoomSource(zoom)
            Title
        }
        .accessibilityAddTraits(selected == true ? .isSelected : [])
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
                            .requestModifier(AnyModifier.cover(slug: nil, sourceID: sourceID, registry: compositor.registry))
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
            .overlay { Status }
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8))
            .overlay(alignment: .topTrailing) { Unread }
            .animation(.settle, value: activity)
            .animation(.settle, value: selected)
    }

    struct CoverState: Equatable {
        var activity: Activity?
        var check: Check?
    }

    enum Check {
        case centre
        case corner
    }

    static func coverState(activity: Activity?, selected: Bool?) -> CoverState {
        guard selected == true else { return CoverState(activity: activity) }
        return CoverState(activity: activity, check: activity == nil ? .centre : .corner)
    }

    static func displayedTitle(_ title: String, obscured: Bool) -> String {
        obscured ? BrailleText.encode(title) : title
    }

    private var Status: some View {
        let state = Self.coverState(activity: activity, selected: selected)

        return ZStack {
            Color.black.opacity(state == CoverState() ? 0 : Layout.scrimOpacity)

            switch state.activity {
            case .checking:
                Image(systemName: "hourglass")
                    .font(.title)
                    .foregroundStyle(.brand)
                    .symbolEffect(.rotate, options: .repeating, isActive: !reduceMotion)
                    .transition(.scale.combined(with: .opacity))
            case .queued:
                Image(systemName: "clock")
                    .font(.title)
                    .foregroundStyle(.white.opacity(0.8))
                    .transition(.scale.combined(with: .opacity))
            case nil:
                EmptyView()
            }

            if let check = state.check {
                let size = check == .corner ? dimensions.size.icon20 : dimensions.size.icon32
                Image(systemName: "checkmark.circle.fill")
                    .resizable()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .success)
                    .frame(width: size, height: size)
                    .padding(check == .corner ? dimensions.spacing.space8 : 0)
                    .frame(
                        maxWidth: .infinity, maxHeight: .infinity,
                        alignment: check == .corner ? .bottomTrailing : .center
                    )
                    .animation(reduceMotion ? .settle : .bouncy, value: check)
                    .transition(.scale.combined(with: .opacity))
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
                .background(.dangerVivid, in: .capsule)
                .padding(dimensions.spacing.space4)
        }
    }

    @ViewBuilder
    private var Title: some View {
        if let title {
            Text(verbatim: Self.displayedTitle(title, obscured: obscured))
                .font(.caption)
                .fontWeight(.medium)
                .lineLimit(Layout.titleLines, reservesSpace: true)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(obscured ? Text("Blurred series") : Text(verbatim: title))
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
