//
//  HeroCard.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import SwiftUI
import Tagged

struct HeroCard: View {
    static let panelHeight: CGFloat = 600

    let entry: HomeViewModel.ContinueEntry
    var obscured: Bool = false
    var onContinue: () -> Void = {}
    var onDetails: () -> Void = {}

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let scrimStops: [(opacity: Double, location: Double)] = [
            (0.0, 0.0),
            (0.30, 0.50),
            (0.60, 0.70),
            (1.0, 1.0),
        ]
        static let eyebrowTracking: CGFloat = 0.6
        static let trackTint: Double = 0.30
        static let trackLabel: Double = 0.55
        static let titleLines = 2
        static let authorLines = 1
        static let transitOpacity: Double = 0.3
        static let transitOffset: CGFloat = 40
        static let overscan: CGFloat = 0.25
        static let tallestCover: CGFloat = 3
        static let backdropBlur: CGFloat = 32
        static let backdropDim: Double = 0.35
    }

    private var displayNumber: Double { entry.target.number }

    private var resuming: Bool {
        if case .resume = entry.target { return true }
        return false
    }

    private var measurable: Bool { entry.totalChapters > 0 }

    private var fraction: Double {
        switch entry.target {
        case .resume(_, _, let pageProgress): return min(max(pageProgress, 0), 1)
        case .start: return 0
        }
    }

    private var position: String {
        guard measurable else { return "" }
        return "Ch \(Self.number(displayNumber)) of \(entry.totalChapters)"
    }

    var body: some View {
        Cover
            .frame(maxWidth: .infinity)
            .frame(height: Self.panelHeight)
            .obscured(obscured)
            .overlay(alignment: .bottom) {
                ZStack(alignment: .bottom) {
                    Scrim
                        .frame(height: Self.panelHeight)

                    Card
                        .scrollTransition(.interactive) { content, phase in
                            content
                                .opacity(phase.isIdentity ? 1 : Layout.transitOpacity)
                                .offset(y: phase.isIdentity ? 0 : Layout.transitOffset)
                        }
                }
            }
    }
}

extension HeroCard {
    fileprivate var Cover: some View {
        GeometryReader { geometry in
            let width = geometry.size.width * (1 + Layout.overscan)
            let travel = -geometry.size.width * Layout.overscan / 2

            CoverImage(url: entry.cover)
                .frame(width: width, height: geometry.size.height)
                .blur(radius: Layout.backdropBlur, opaque: true)
                .overlay(Palette.canvas.opacity(Layout.backdropDim))
                .overlay(alignment: .top) {
                    CoverImage(url: entry.cover, contentMode: .fit)
                        .frame(
                            width: width,
                            height: width * Layout.tallestCover,
                            alignment: .top
                        )
                }
                .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                    content.offset(x: phase.value * travel)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
    }

    fileprivate var Scrim: some View {
        LinearGradient(
            stops: Layout.scrimStops.map {
                .init(color: Palette.canvas.opacity($0.opacity), location: $0.location)
            },
            startPoint: .top,
            endPoint: .bottom
        )
        .allowsHitTesting(false)
    }

    fileprivate var Card: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Meta
                    .padding(.bottom, dimensions.spacing.space4)

                Text(entry.title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                    .lineLimit(Layout.titleLines)
                    .multilineTextAlignment(.leading)

                if let authors = entry.authors {
                    Text(authors)
                        .font(.footnote)
                        .foregroundStyle(.muted)
                        .lineLimit(Layout.authorLines)
                        .truncationMode(.tail)
                }
            }

            Actions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, dimensions.spacing.space24)
        .padding(.bottom, dimensions.spacing.space40)
    }
}

extension HeroCard {
    @ViewBuilder
    fileprivate var Meta: some View {
        let position = position

        if !position.isEmpty || entry.unreadCount > 0 {
            HStack(spacing: dimensions.spacing.space4) {
                if !position.isEmpty {
                    Text(position)
                }

                if entry.unreadCount > 0 {
                    if !position.isEmpty {
                        Text("·")
                    }

                    Text("\(entry.unreadCount) NEW")
                        .foregroundStyle(.warning)
                }
            }
            .font(.caption2.weight(.bold))
            .textCase(.uppercase)
            .tracking(Layout.eyebrowTracking)
            .foregroundStyle(.muted)
            .lineLimit(1)
        }
    }

    fileprivate var Actions: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Button(action: onContinue) {
                Resume
            }
            .buttonStyle(.plain)

            Button(action: onDetails) {
                HStack(spacing: dimensions.spacing.space8) {
                    Image(systemName: "info.circle")
                        .font(.footnote.weight(.bold))

                    Text("Details")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.textPrimary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, dimensions.spacing.space16)
                .padding(.vertical, dimensions.spacing.space12)
                .glassEffect(.regular, in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    fileprivate var Resume: some View {
        if measurable {
            ResumeFace(faded: true)
                .overlay {
                    GeometryReader { geometry in
                        ResumeFace(faded: false)
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .mask(alignment: .leading) {
                                Rectangle()
                                    .frame(width: geometry.size.width * fraction)
                            }
                    }
                    .allowsHitTesting(false)
                }
                .contentShape(.capsule)
        } else {
            ResumeFace(faded: false)
                .contentShape(.capsule)
        }
    }

    fileprivate func ResumeFace(faded: Bool) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: "play.fill")
                .font(.footnote.weight(.bold))

            Text(
                resuming
                    ? "Continue Ch \(Self.number(entry.target.number))"
                    : "Start Ch \(Self.number(entry.target.number))"
            )
            .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(Palette.onBrand.opacity(faded ? Layout.trackLabel : 1))
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .padding(.vertical, dimensions.spacing.space12)
        .background(
            Palette.brand.opacity(faded ? Layout.trackTint : 1),
            in: .capsule
        )
    }

    fileprivate static func number(_ value: Double) -> String {
        let rounded = value.rounded()
        return abs(value - rounded) < 0.001 ? String(Int(rounded)) : String(format: "%g", value)
    }
}
