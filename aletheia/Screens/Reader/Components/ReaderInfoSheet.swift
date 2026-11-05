//
//  ReaderInfoSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Kingfisher
import SwiftUI

struct ReaderInfoSheet: View {
    let load: () async -> ReaderViewModel.Info?

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss
    @Environment(\.compositor) private var compositor

    @State private var info: ReaderViewModel.Info?

    private enum Layout {
        static let fade: TimeInterval = 0.25
        static let coverWidth: CGFloat = 120
        static let coverAspect: CGFloat = 11 / 16
        static let fillOpacity: Double = 0.08
        static let tagCeiling = 12
        static let titleHeight: CGFloat = 22
        static let lineHeight: CGFloat = 12
        static let authorWidth: CGFloat = 120
        static let headingWidth: CGFloat = 88
        static let badgeWidth: CGFloat = 64
        static let badgeHeight: CGFloat = 18
        static let synopsisLines = 4
        static let lastLineInset: CGFloat = 96
    }

    var body: some View {
        NavigationStack {
            Content
                .toolbarTitleDisplayMode(.inline)
                .containerBackground(.clear, for: .navigation)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                            .labelStyle(.iconOnly)
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .environment(\.colorScheme, .dark)
        .task { info = await load() }
    }

    @ViewBuilder
    private var Content: some View {
        if let info {
            ScrollView {
                VStack(alignment: .leading, spacing: dimensions.spacing.space20) {
                    Header(info)

                    if let synopsis = info.synopsis {
                        Synopsis(synopsis)
                    }

                    if !info.tags.isEmpty {
                        Tags(info.tags)
                    }
                }
                .padding(.horizontal, dimensions.spacing.space16)
                .padding(.top, dimensions.spacing.space8)
                .padding(.bottom, dimensions.spacing.space32)
            }
        } else {
            Skeleton
        }
    }

    private var Skeleton: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space20) {
            HStack(alignment: .top, spacing: dimensions.spacing.space16) {
                Fill(dimensions.radius.radius8)
                    .frame(
                        width: Layout.coverWidth,
                        height: Layout.coverWidth / Layout.coverAspect
                    )

                VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                    Fill().frame(height: Layout.titleHeight)
                    Fill().frame(width: Layout.authorWidth, height: Layout.lineHeight)

                    HStack(spacing: dimensions.spacing.space4) {
                        Fill(.infinity).frame(width: Layout.badgeWidth, height: Layout.badgeHeight)
                        Fill(.infinity).frame(width: Layout.badgeWidth, height: Layout.badgeHeight)
                    }
                    .padding(.top, dimensions.spacing.space2)
                }
            }

            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                Fill().frame(width: Layout.headingWidth, height: Layout.lineHeight)

                ForEach(0..<Layout.synopsisLines, id: \.self) { line in
                    Fill()
                        .frame(height: Layout.lineHeight)
                        .padding(.trailing, line == Layout.synopsisLines - 1 ? Layout.lastLineInset : 0)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.top, dimensions.spacing.space8)
        .padding(.bottom, dimensions.spacing.space32)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func Fill(_ radius: CGFloat? = nil) -> some View {
        RoundedRectangle(cornerRadius: radius ?? dimensions.radius.radius4, style: .continuous)
            .fill(.primary.opacity(Layout.fillOpacity))
    }

    private func Header(_ info: ReaderViewModel.Info) -> some View {
        HStack(alignment: .top, spacing: dimensions.spacing.space16) {
            KFImage(info.cover)
                .requestModifier(
                    AnyModifier.cover(
                        slug: info.sourceSlug, registry: compositor.registry, referer: info.referer))
                .placeholder {
                    RoundedRectangle(cornerRadius: dimensions.radius.radius8, style: .continuous)
                        .fill(.primary.opacity(Layout.fillOpacity))
                        .shimmer()
                }
                .fade(duration: Layout.fade)
                .resizable()
                .scaledToFill()
                .frame(
                    width: Layout.coverWidth,
                    height: Layout.coverWidth / Layout.coverAspect
                )
                .clipShape(.rect(cornerRadius: dimensions.radius.radius8, style: .continuous))

            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                Text(info.title)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .fixedSize(horizontal: false, vertical: true)

                if let authors = info.authors {
                    Text(authors)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                FlowLayout(spacing: dimensions.spacing.space4) {
                    if let publication = info.publication {
                        Badge(
                            text: publication.label, tone: publication.tone, size: .compact)
                    }
                    if let classification = info.classification {
                        Badge(
                            text: classification.label, tone: classification.tone,
                            size: .compact)
                    }
                }
            }
        }
    }

    private func Synopsis(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            SectionHeader("Synopsis")

            Text(text.toSynopsis())
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func Tags(_ tags: [String]) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            SectionHeader("Tags")

            FlowLayout(spacing: dimensions.spacing.space8) {
                ForEach(tags.prefix(Layout.tagCeiling), id: \.self) { tag in
                    Badge(text: tag, tone: .neutral, size: .compact)
                }
            }
        }
    }
}
