//
//  DetailsRecommendationCarousel.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import SwiftUI

struct DetailsRecommendationCarousel: View {
    let title: Text
    let picks: [Recommendation]
    var owned: Set<Int32> = []
    let onSearch: (String) -> Void

    @Environment(\.dimensions) private var dimensions

    @State private var position = ScrollPosition(idType: Recommendation.ID.self)

    private enum Layout {
        static let titleLines = 2
        static let visiblePages = 7
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            HStack(spacing: dimensions.spacing.space8) {
                title
                    .font(.headline)
                    .lineLimit(Layout.titleLines)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)

                PageIndicator(count: picks.count, current: current, visible: Layout.visiblePages)
            }

            ScrollView(.horizontal) {
                LazyHStack(spacing: dimensions.spacing.space8) {
                    ForEach(picks) { result in
                        DetailsRecommendationCard(result: result, inLibrary: owned.contains(result.id))
                            .containerRelativeFrame(.horizontal)
                            .tappable { onSearch(result.title) }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
            .scrollPosition($position)
        }
        .sensoryFeedback(.selection, trigger: current)
    }

    private var current: Int {
        position.viewID(type: Recommendation.ID.self)
            .flatMap { id in picks.firstIndex { $0.id == id } } ?? 0
    }
}

struct DetailsRecommendationCard: View {
    let result: Recommendation
    var inLibrary = false

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let cover = CGSize(width: 96, height: 140)
        static let coverZoom: CGFloat = 1.12
        static let coverParallax: CGFloat = 10
        static let contentParallax: CGFloat = 48
        static let contentFade = 0.6
        static let backdropSample = CGSize(width: 40, height: 58)
        static let backdropBlur: CGFloat = 40
        static let backdropZoom: CGFloat = 1.5
        static let backdropParallax: CGFloat = 120
        static let backdropTint = 0.75
        static let dot: CGFloat = 6
        static let titleLines = 2
        static let synopsisLines = 4
        static let tagLimit = 6
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            HStack(alignment: .top, spacing: dimensions.spacing.space12) {
                Cover

                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(result.title)
                        .font(.headline)
                        .lineLimit(Layout.titleLines)

                    if let creators {
                        Text(creators)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: dimensions.spacing.space8)

                    Facts
                }
                .frame(maxWidth: .infinity, minHeight: Layout.cover.height, alignment: .topLeading)
            }

            Text(result.synopsis ?? "")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(Layout.synopsisLines, reservesSpace: true)

            TagStrip(tags: result.tags, limit: Layout.tagLimit)
        }
        .padding(dimensions.spacing.space16)
        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
            content
                .offset(x: phase.value * Layout.contentParallax)
                .opacity(1 - abs(phase.value) * Layout.contentFade)
        }
        .background { Backdrop }
        .clipShape(.rect(cornerRadius: dimensions.radius.radius16, style: .continuous))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var Cover: some View {
        CoverImage(url: result.cover, downsampleSize: Layout.cover)
            .scaleEffect(Layout.coverZoom)
            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                content.offset(x: -phase.value * Layout.coverParallax)
            }
            .frame(width: Layout.cover.width, height: Layout.cover.height)
            .overlay {
                if inLibrary {
                    CoverMarker()
                }
            }
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8, style: .continuous))
    }

    private var Backdrop: some View {
        Palette.surface
            .overlay {
                CoverImage(url: result.cover, downsampleSize: Layout.backdropSample)
                    .scaleEffect(Layout.backdropZoom)
                    .blur(radius: Layout.backdropBlur, opaque: true)
                    .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                        content.offset(x: -phase.value * Layout.backdropParallax)
                    }
                    .overlay(Palette.surface.opacity(Layout.backdropTint))
            }
            .clipped()
            .accessibilityHidden(true)
    }

    private var Facts: some View {
        let publication = result.publication

        return HStack(spacing: dimensions.spacing.space8) {
            if let year = result.year {
                Text(verbatim: String(year))
            }
            if publication != .Unknown {
                HStack(spacing: dimensions.spacing.space4) {
                    Circle()
                        .fill(publication.tone.text)
                        .frame(width: Layout.dot, height: Layout.dot)
                    Text(publication.label)
                }
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private var creators: String? {
        result.creators.isEmpty ? nil : result.creators.joined(separator: ", ")
    }
}
