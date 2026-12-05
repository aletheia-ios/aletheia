//
//  DetailsRecommendations.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import SwiftUI

struct DetailsRecommendations: View {
    let phase: RecommendationsPhase
    let results: [Recommendation]
    var themed: [ThemedRail] = []
    var owned: Set<Int32> = []
    let onSearch: (String) -> Void
    let onChooseModel: () -> Void
    let onRetry: () -> Void

    @Environment(\.dimensions) private var dimensions

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Recommendations")

            if phase == .content {
                VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                    DetailsRecommendationCarousel(
                        title: Text("Similar Titles"), picks: results, owned: owned,
                        onSearch: onSearch)

                    ForEach(themed) { rail in
                        Divider()
                            .transition(.opacity)
                        DetailsRecommendationCarousel(
                            title: Text("Series with \"\(rail.name)\""), picks: rail.picks,
                            owned: owned,
                            onSearch: onSearch
                        )
                        .transition(.opacity)
                    }
                }
                .transition(.opacity)
            } else {
                Placeholder
                    .transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .animation(.settle, value: themed)
    }

    @ViewBuilder
    private var Placeholder: some View {
        switch phase {
        case .pending, .content:
            UnavailableView(title: Text("Finding Recommendations")) {
                Spinner()
            } description: {
                Text("Looking for titles like this one.")
            } actions: {
                EmptyView()
            }
            .shimmer()
        case .empty:
            UnavailableView("No Similar Titles", systemImage: "sparkle.magnifyingglass") {
                Text("Nothing else in the catalogue matched closely enough.")
            }
        case .noModel:
            UnavailableView("No Recommendation Model", systemImage: "sparkles") {
                Text("Download a model in Settings > Recommendations to see titles like this one.")
            } actions: {
                Button("Choose a Model", action: onChooseModel)
            }
        case .failed:
            UnavailableView(
                "Couldn't Load Recommendations", systemImage: "exclamationmark.triangle"
            ) {
                Text("Something went wrong reading the recommendation model.")
            } actions: {
                Button("Try Again", action: onRetry)
            }
        }
    }
}
