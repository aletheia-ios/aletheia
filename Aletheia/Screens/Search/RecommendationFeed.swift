//
//  RecommendationFeed.swift
//  Aletheia
//
//  Created by Angelo Carasig on 19/10/2026.
//

import Kingfisher
import SwiftUI

struct RecommendationFeed: View {
    let results: [StoryResult]
    let onOpen: (Recommendation) -> Void

    var body: some View {
        LazyVStack(spacing: FeedLayout.gap) {
            ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                FeedRow(result: result, index: index)
                    .contentShape(.rect)
                    .tappable { onOpen(result.recommendation) }
            }
        }
    }
}

struct RecommendationFeedSkeleton: View {
    var body: some View {
        VStack(spacing: FeedLayout.gap) {
            ForEach(0..<FeedLayout.skeletonCount, id: \.self) { index in
                FeedRow(
                    result: StoryResult(recommendation: FeedLayout.skeleton, inLibrary: false),
                    index: index, live: false)
            }
        }
        .redacted(reason: .placeholder)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct BackToTopButton: View {
    @Binding var position: ScrollPosition

    @Environment(\.dimensions) private var dimensions
    @State private var rewinds = 0

    var body: some View {
        Image(systemName: "arrow.up")
            .font(.body.weight(.semibold))
            .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
            .glassEffect(.regular.interactive(), in: .circle)
            .tappable {
                rewinds += 1
                withAnimation(.settle) { position.scrollTo(edge: .top) }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: rewinds)
            .accessibilityLabel("Back to Top")
    }
}

private enum FeedLayout {
    static let coverWidth: CGFloat = 136
    static let coverAspect: CGFloat = 11 / 16
    static let tilt: Double = 3
    static let slide: CGFloat = 40
    static let parallax: CGFloat = 0.06
    static let edgeFade = 0.6
    static let ruleWidth: CGFloat = 1
    static let ruleOpacity = 0.3
    static let numberWidth: CGFloat = 24
    static let gap: CGFloat = 115
    static let skeletonCount = 4
    static let placeholder: Double = 0.16
    static let fade: TimeInterval = 0.25
    static let synopsisLines = 5
    static let tagLimit = 3
    static let skeleton = Recommendation(
        id: 0, title: "Placeholder series title", cover: nil,
        synopsis: "A few lines of synopsis to stand in for the real one, long enough to wrap.",
        tags: [], creators: ["Author name"], type: .other,
        classification: .Unknown, publication: .Unknown, year: 2024)
}

private struct FeedRow: View {
    let result: StoryResult
    let index: Int
    var live = true

    @Environment(\.dimensions) private var dimensions
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let item = result.recommendation
        let flipped = !index.isMultiple(of: 2)

        HStack(alignment: .center, spacing: dimensions.spacing.space16) {
            if !flipped {
                Cover(item.cover, tilt: -FeedLayout.tilt)
            }

            VStack(alignment: flipped ? .trailing : .leading, spacing: dimensions.spacing.space4) {
                Eyebrow(item)

                Text(item.title)
                    .font(.title3)
                    .fontWeight(.bold)
                    .lineLimit(2)

                if let creator = item.creators.first {
                    Text(creator)
                        .font(.subheadline)
                        .foregroundStyle(.muted)
                        .lineLimit(1)
                }

                if let synopsis = item.synopsis {
                    Text(synopsis.toSynopsis(links: false))
                        .font(.footnote)
                        .foregroundStyle(.muted)
                        .lineLimit(FeedLayout.synopsisLines)
                        .padding(.top, dimensions.spacing.space4)
                }

                TagStrip(tags: item.tags, limit: FeedLayout.tagLimit)
                    .padding(.top, dimensions.spacing.space8)

                Rule(index + 1, flipped: flipped)
                    .padding(.top, dimensions.spacing.space8)
            }
            .multilineTextAlignment(flipped ? .trailing : .leading)
            .frame(maxWidth: .infinity, alignment: flipped ? .trailing : .leading)

            if flipped {
                Cover(item.cover, tilt: FeedLayout.tilt)
            }
        }
        .accessibilityElement(children: .combine)
        .scrollTransition(.interactive) { [live] content, phase in
            let away = live ? abs(phase.value) : 0
            return content
                .opacity(1 - away * FeedLayout.edgeFade)
                .offset(x: away * (flipped ? FeedLayout.slide : -FeedLayout.slide))
        }
    }

    private func Eyebrow(_ item: Recommendation) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            if let year = item.year {
                Text(verbatim: String(year))
                    .foregroundStyle(.muted)
            }
            if item.year != nil, item.publication != .Unknown {
                Text(verbatim: "\u{00B7}")
                    .foregroundStyle(.muted)
            }
            if item.publication != .Unknown {
                Text(item.publication.label)
                    .foregroundStyle(item.publication.tone.text)
            }
        }
        .textCase(.uppercase)
        .font(.system(.caption2, design: .monospaced))
        .fontWeight(.heavy)
    }

    private func Rule(_ number: Int, flipped: Bool) -> some View {
        let label = Text(verbatim: String(format: "%02d", number))
            .font(.system(.caption, design: .monospaced))
            .fontWeight(.heavy)
            .foregroundStyle(.muted)
            .frame(width: FeedLayout.numberWidth)

        return HStack(spacing: dimensions.spacing.space8) {
            if flipped {
                label
            }
            Rectangle()
                .fill(.muted.opacity(FeedLayout.ruleOpacity))
                .frame(height: FeedLayout.ruleWidth)
            if !flipped {
                label
            }
        }
    }

    private func Cover(_ url: URL?, tilt: Double) -> some View {
        KFImage(url)
            .setProcessor(
                CoverDownsampler(
                    size: CGSize(width: FeedLayout.coverWidth, height: FeedLayout.coverWidth / FeedLayout.coverAspect),
                    mode: .fill))
            .scaleFactor(displayScale)
            .placeholder {
                RoundedRectangle(cornerRadius: dimensions.radius.radius8, style: .continuous)
                    .fill(.primary.opacity(FeedLayout.placeholder))
            }
            .fade(duration: FeedLayout.fade)
            .resizable()
            .scaledToFill()
            .frame(width: FeedLayout.coverWidth, height: FeedLayout.coverWidth / FeedLayout.coverAspect)
            .overlay {
                if result.inLibrary {
                    CoverMarker()
                }
            }
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8, style: .continuous))
            .rotationEffect(.degrees(tilt))
            .visualEffect { [live] content, proxy in
                let frame = proxy.frame(in: .scrollView)
                let middle = (proxy.bounds(of: .scrollView)?.height ?? frame.height) / 2
                return content.offset(y: live ? (frame.midY - middle) * -FeedLayout.parallax : 0)
            }
    }
}
