//
//  HeroCard.swift
//  Aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import SwiftUI
import Tagged

struct HeroCard: View {
    static let panelHeight: CGFloat = 700
    static let footerHeight: CGFloat = Dimensions.Spacing.space48
    static let pillMinWidth: CGFloat = 176
    static let trackerSize: CGFloat = 28

    let entry: HomeViewModel.ContinueEntry
    var obscured: Bool = false
    var onContinue: () -> Void = {}
    var onDetails: () -> Void = {}

    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.compositor) private var compositor

    private enum Layout {
        static let scrimStops: [(opacity: Double, location: Double)] = [
            (0.0, 0.4),
            (0.6, 0.58),
            (0.9, 0.74),
            (1.0, 0.86),
        ]
        static let blurStart: Double = scrimStops[0].location
        static let blurEnd: Double = scrimStops[scrimStops.count - 1].location
        static let overscan: CGFloat = 0.4
        static let backdropBlur: CGFloat = 11
        static let titleLines = 2
        static let authorLines = 1
        static let authorOpacity: Double = 0.85
        static let dividerWidth: CGFloat = 1
        static let dividerHeight: CGFloat = 14
        static let dividerOpacity: Double = 0.5
        static let untrackedOpacity: Double = 0.35
        static let ringWidth: CGFloat = 2
        static let ringGap: CGFloat = 3
        static let ringTrack: Double = 0.2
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

    var body: some View {
        Cover
            .frame(maxWidth: .infinity)
            .frame(height: Self.panelHeight)
            .obscured(obscured)
            .overlay { Scrim }
            .overlay(alignment: .bottom) { Copy }
    }
}

extension HeroCard {
    static func sample(for size: CGSize) -> CGSize? {
        guard size.width > 0, size.height > 0 else { return nil }

        return CGSize(
            width: (size.width * (1 + Layout.overscan)).rounded(), height: size.height.rounded())
    }

    fileprivate var Cover: some View {
        GeometryReader { geometry in
            let width = geometry.size.width * (1 + Layout.overscan)
            let travel = reduceMotion ? 0 : -geometry.size.width * Layout.overscan / 2

            if let sample = Self.sample(for: geometry.size) {
                CoverImage(
                    url: entry.cover, sourceID: entry.sourceId, decode: .fill(sample)
                )
                .frame(width: width, height: geometry.size.height)
                .blur(radius: Layout.backdropBlur, opaque: true)
                .overlay(alignment: .top) {
                    CoverImage(
                        url: entry.cover, sourceID: entry.sourceId, decode: .fill(sample)
                    )
                    .frame(width: width, height: geometry.size.height, alignment: .top)
                    .clipped()
                    .mask {
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: Layout.blurStart),
                                .init(color: .clear, location: Layout.blurEnd),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                }
                .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                    content.offset(x: phase.value * travel)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
            }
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

    fileprivate var Copy: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(entry.title)
                    .font(.title.bold())
                    .foregroundStyle(.textPrimary)
                    .lineLimit(Layout.titleLines)
                    .multilineTextAlignment(.leading)

                if let authors = entry.authors {
                    Text(authors)
                        .font(.body)
                        .foregroundStyle(.textPrimary.opacity(Layout.authorOpacity))
                        .lineLimit(Layout.authorLines)
                        .truncationMode(.tail)
                }

                HStack(spacing: dimensions.spacing.space12) {
                    Facts
                    Spacer(minLength: 0)
                    Trackers
                }
            }

            Actions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, dimensions.screenMargin)
        .padding(.bottom, Self.footerHeight)
    }

    fileprivate var Facts: some View {
        HStack(spacing: dimensions.spacing.space12) {
            ForEach(facts.indices, id: \.self) { index in
                if index > 0 {
                    Rectangle()
                        .fill(.muted.opacity(Layout.dividerOpacity))
                        .frame(width: Layout.dividerWidth, height: Layout.dividerHeight)
                }
                facts[index]
            }
        }
        .font(.footnote)
        .foregroundStyle(.muted)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private var facts: [Text] {
        var out: [Text] = []
        if measurable {
            if resuming {
                out.append(Text("Chapter \(Self.number(displayNumber)) of \(entry.totalChapters)"))
            } else {
                out.append(Text("^[\(entry.totalChapters) chapter](inflect: true)"))
            }
        }
        if let publication = entry.publication, publication != .Unknown {
            out.append(Text(publication.label))
        }
        return out
    }

    fileprivate var Trackers: some View {
        let accounts = compositor.trackers.accounts
        let signedOut = compositor.trackers.needingSignIn

        return HStack(spacing: dimensions.spacing.space8) {
            ForEach(Tracker.allCases) { tracker in
                let linked = entry.trackers.contains(tracker)
                let syncing = linked && accounts[tracker] != nil && !signedOut.contains(tracker)

                Image(tracker.icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Self.trackerSize, height: Self.trackerSize)
                    .clipShape(.rect(cornerRadius: dimensions.radius.radius4))
                    .grayscale(syncing ? 0 : 1)
                    .opacity(syncing ? 1 : Layout.untrackedOpacity)
                    .accessibilityLabel(
                        syncing
                            ? "Tracked on \(tracker.name)"
                            : linked
                                ? "Linked to \(tracker.name), sign in to sync"
                                : "Not tracked on \(tracker.name)")
            }
        }
        .accessibilityElement(children: .combine)
    }

    fileprivate var Actions: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Text("\(resuming ? "Continue" : "Start") Chapter \(Self.number(displayNumber))")
                .font(.headline)
                .foregroundStyle(.canvas)
                .lineLimit(1)
                .padding(.horizontal, dimensions.spacing.space32)
                .frame(minWidth: Self.pillMinWidth)
                .frame(height: dimensions.size.control)
                .background(.textPrimary, in: .capsule)
                .overlay { Progress }
                .contentShape(.capsule)
                .tappable(action: onContinue)
                .accessibilityValue(
                    resuming
                        ? Text(fraction, format: .percent.precision(.fractionLength(0))) : Text(""))

            Spacer(minLength: 0)

            Image(systemName: "info")
                .font(.headline)
                .frame(width: dimensions.size.control, height: dimensions.size.control)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(.circle)
                .tappable(action: onDetails)
                .accessibilityLabel("Details")
        }
    }

    @ViewBuilder
    fileprivate var Progress: some View {
        if resuming {
            let inset = -(Layout.ringGap + Layout.ringWidth / 2)

            ZStack {
                Capsule()
                    .inset(by: inset)
                    .stroke(.textPrimary.opacity(Layout.ringTrack), lineWidth: Layout.ringWidth)
                Capsule()
                    .inset(by: inset)
                    .trim(from: 0, to: fraction)
                    .stroke(
                        .textPrimary,
                        style: StrokeStyle(lineWidth: Layout.ringWidth, lineCap: .round))
            }
            .allowsHitTesting(false)
        }
    }

    fileprivate static func number(_ value: Double) -> String {
        let rounded = value.rounded()
        return abs(value - rounded) < 0.001 ? String(Int(rounded)) : String(format: "%g", value)
    }
}
