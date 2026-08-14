//
//  DetailsRecommendations.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import SwiftUI
import Tagged

struct DetailsRecommendations: View {
    let phase: LoadPhase
    let results: [Recommendation]
    let onOpen: (Recommendation) -> Void

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let skeletonCount = 6
        static let carouselVisible = 3
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Similar Titles")

            ZStack(alignment: .topLeading) {
                switch phase {
                case .pending:
                    Rail {
                        ForEach(0..<Layout.skeletonCount, id: \.self) { _ in Slot { SourceCard() } }
                    }
                    .scrollDisabled(true)
                    .shimmer()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
                case .content:
                    Rail {
                        ForEach(results) { result in
                            Slot {
                                Card(result: result)
                                    .tappable { onOpen(result) }
                            }
                        }
                    }
                    .transition(.opacity)
                case .empty, .failed:
                    Text("Nothing similar found for this title.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, dimensions.spacing.space8)
                        .transition(.opacity)
                }
            }
            .animation(.settle, value: phase)
        }
    }

    private func Card(result: Recommendation) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
            SourceCard(stub: result.stub)
                .overlay(alignment: .topTrailing) {
                    Badge(text: result.confidence.percent, tone: .neutral, size: .compact)
                        .padding(dimensions.spacing.space8)
                }

            Text("z \(result.score.formatted(.number.precision(.fractionLength(2))))")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private func Rail<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: dimensions.spacing.space12) {
                content()
            }
        }
    }

    private func Slot<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .containerRelativeFrame(
                .horizontal,
                count: Layout.carouselVisible,
                spacing: dimensions.spacing.space12
            )
    }
}

private extension Recommendation {
    var stub: SeriesStub {
        SeriesStub(slug: String(catalogId.rawValue), title: title, cover: cover)
    }
}
