//
//  DetailsRecommendationSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Kingfisher
import SwiftUI

struct DetailsRecommendationSheet: View {
    let result: Recommendation
    var onSearch: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let coverWidth: CGFloat = 120
        static let coverAspect: CGFloat = 11 / 16
        static let tagLimit = 12
        static let fade: TimeInterval = 0.25
        static let tint: Double = 0.1
        static let placeholder: Double = 0.08
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: dimensions.spacing.space20) {
                    Header
                    FindIt
                    if let synopsis = result.synopsis { Synopsis(synopsis) }
                    if !result.tags.isEmpty { Tags }
                }
                .padding(.horizontal, dimensions.spacing.space16)
                .padding(.bottom, dimensions.spacing.space32)
            }
            .navigationTitle("Similar Title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Close")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var FindIt: some View {
        Text("Search Every Source")
            .font(.headline)
            .foregroundStyle(.brand)
            .frame(maxWidth: .infinity)
            .padding(.vertical, dimensions.spacing.space12)
            .background(.brand.opacity(Layout.tint))
            .clipShape(.rect(cornerRadius: dimensions.radius.radius12))
            .tappable {
                onSearch(result.title)
                dismiss()
            }
            .accessibilityLabel("Search every source for \(result.title)")
    }

    private var Header: some View {
        HStack(alignment: .top, spacing: dimensions.spacing.space16) {
            KFImage(result.cover)
                .placeholder {
                    RoundedRectangle(cornerRadius: dimensions.radius.radius8, style: .continuous)
                        .fill(.primary.opacity(Layout.placeholder))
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
                Text(result.title)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .fixedSize(horizontal: false, vertical: true)

                if !result.creators.isEmpty {
                    Text(result.creators.joined(separator: ", "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                FlowLayout(spacing: dimensions.spacing.space4) {
                    Badge(text: result.type.label, tone: .neutral, size: .compact)
                    Badge(
                        text: result.publication.rawValue,
                        tone: result.publication.tone,
                        size: .compact)
                    Badge(
                        text: result.classification.rawValue,
                        tone: result.classification.tone,
                        size: .compact)
                    if let year = result.year {
                        Badge(text: String(year), tone: .neutral, size: .compact)
                    }
                }
            }
        }
    }

    private var Tags: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            SectionHeader("Tags")
            FlowLayout(spacing: dimensions.spacing.space8) {
                ForEach(result.tags.prefix(Layout.tagLimit), id: \.self) { tag in
                    Badge(text: tag, tone: .neutral, size: .compact)
                }
            }
        }
    }

    private func Synopsis(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            SectionHeader("Synopsis")
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
