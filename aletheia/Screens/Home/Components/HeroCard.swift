//
//  HeroCard.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import SwiftUI
import Tagged

struct HeroCard: View {
    static let panelHeight: CGFloat = 700
    static let footerHeight: CGFloat = Dimensions.Size.control + Dimensions.Spacing.space8

    let entry: HomeViewModel.ContinueEntry
    var obscured: Bool = false
    var onContinue: () -> Void = {}

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let scrimStops: [(opacity: Double, location: Double)] = [
            (0.0, 0.54),
            (0.55, 0.71),
            (0.92, 0.85),
            (1.0, 1.0),
        ]
        static let blurStart: Double = 0.55
        static let blurEnd: Double = 0.78
        static let overscan: CGFloat = 0.4
        static let backdropBlur: CGFloat = 22
        static let titleLines = 2
        static let authorLines = 1
        static let ruleHeight: CGFloat = 2
        static let ruleTrack: Double = 0.18
        static let headlineScale: CGFloat = 0.7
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
            .contentShape(.rect)
            .modifier(Resume(action: onContinue))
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
                .overlay(alignment: .top) {
                    CoverImage(url: entry.cover)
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
        VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                Headline

                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(entry.title)
                        .font(.body.weight(.semibold))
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
            }

            Rule
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, dimensions.spacing.space24)
        .padding(.bottom, Self.footerHeight + dimensions.spacing.space20)
    }

    fileprivate var Headline: some View {
        (Text(resuming ? "Continue " : "Start ")
            .foregroundStyle(.muted)
            .fontWeight(.semibold)
            + Text("Chapter \(Self.number(displayNumber))")
            .foregroundStyle(.textPrimary)
            .fontWeight(.bold))
            .font(.largeTitle)
            .lineLimit(1)
            .minimumScaleFactor(Layout.headlineScale)
    }

    @ViewBuilder
    fileprivate var Rule: some View {
        if measurable {
            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                Capsule()
                    .fill(.primary.opacity(Layout.ruleTrack))
                    .frame(height: Layout.ruleHeight)
                    .overlay(alignment: .leading) {
                        GeometryReader { geometry in
                            Capsule()
                                .fill(.brand)
                                .frame(width: geometry.size.width * fraction)
                        }
                    }

                HStack {
                    if resuming {
                        Text("Chapter \(Self.number(displayNumber)) of \(entry.totalChapters)")
                    } else {
                        Text("^[\(entry.totalChapters) chapter](inflect: true)")
                    }
                    Spacer()
                    if resuming {
                        Text(fraction, format: .percent.precision(.fractionLength(0)))
                            .fontWeight(.semibold)
                    }
                }
                .font(.caption)
                .foregroundStyle(.muted)
                .lineLimit(1)
            }
        }
    }


    private struct Resume: ViewModifier {
        let action: () -> Void

        func body(content: Content) -> some View {
            Button(action: action) { content }
                .buttonStyle(.plain)
                .accessibilityLabel("Continue reading")
        }
    }

    fileprivate static func number(_ value: Double) -> String {
        let rounded = value.rounded()
        return abs(value - rounded) < 0.001 ? String(Int(rounded)) : String(format: "%g", value)
    }
}
