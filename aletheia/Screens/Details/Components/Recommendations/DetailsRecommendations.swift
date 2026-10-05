//
//  DetailsRecommendations.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import SwiftUI

struct DetailsRecommendations: View {
    let phase: RecommendationsPhase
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
                        ForEach(0..<Layout.skeletonCount, id: \.self) { _ in
                            Slot { SourceCard() }
                        }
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
                                SourceCard(stub: result.stub)
                                    .tappable { onOpen(result) }
                            }
                        }
                    }
                    .transition(.opacity)
                case .empty:
                    ContentUnavailableView(
                        "No Similar Titles",
                        systemImage: "sparkle.magnifyingglass",
                        description: Text("Nothing else in the catalogue matched closely enough.")
                    )
                    .transition(.opacity)
                case .noModel:
                    ContentUnavailableView(
                        "No Recommendation Model",
                        systemImage: "sparkles",
                        description: Text("Download a model in Settings to see titles like this one.")
                    )
                    .transition(.opacity)
                case .failed:
                    ContentUnavailableView(
                        "Couldn't Load Recommendations",
                        systemImage: "exclamationmark.triangle",
                        description: Text("Something went wrong reading the recommendation model.")
                    )
                    .transition(.opacity)
                }
            }
            .animation(.settle, value: phase)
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

extension Recommendation {
    fileprivate var stub: SeriesStub {
        SeriesStub(
            slug: String(id), title: title, cover: cover, adult: classification == .Explicit)
    }
}
