//
//  DetailsMerge.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import SwiftUI

struct DetailsMerge: View {
    let source: Side
    let candidates: [Candidate]
    let isLoading: Bool
    var onSearch: (String) async -> Void
    var onMerge: (Int64) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private enum Layout {
        static let skeletonRows = 4
    }

    private enum Timing {
        static let debounce: Duration = .milliseconds(250)
    }

    private var phase: LoadPhase {
        if !candidates.isEmpty { .content } else if isLoading { .pending } else { .empty }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                switch phase {
                case .content:
                    Results
                        .transition(.opacity)
                case .pending:
                    Skeleton
                        .transition(.opacity)
                default:
                    Empty
                        .transition(.opacity)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .animation(.settle, value: phase)
            .padding(.top, dimensions.spacing.space8)
            .searchable(
                text: $searchText, placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search your library"
            )
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .navigationTitle("Merge Into")
            .navigationSubtitle("Pick the series this one belongs with")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .navigationDestination(for: Candidate.self) { candidate in
                MergeReview(source: source, target: candidate, onMerge: onMerge)
            }
            .containerBackground(.clear, for: .navigation)
        }
        .task(id: searchText) {
            if !searchText.isEmpty {
                try? await Task.sleep(for: Timing.debounce)
                guard !Task.isCancelled else { return }
            }
            await onSearch(searchText)
        }
    }
}

extension DetailsMerge {
    fileprivate var Results: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                SectionHeader(searchText.isEmpty ? "Same Series" : "Closest Matches")

                LazyVStack(spacing: dimensions.spacing.space8) {
                    ForEach(candidates) { candidate in
                        NavigationLink(value: candidate) {
                            Row(candidate)
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    fileprivate func Row(_ candidate: Candidate) -> some View {
        LibrarySeriesRow(
            title: candidate.title,
            detail: Detail(candidate),
            cover: candidate.cover,
            referer: candidate.referer,
            slug: candidate.sourceSlug,
            style: .card
        ) {
            if !candidate.definite {
                Text("\(candidate.match)%")
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("\(candidate.match) percent match")
            }
        }
    }

    fileprivate func Detail(_ candidate: Candidate) -> Text {
        let dot = Text(verbatim: "·").foregroundStyle(.tertiary)
        if candidate.total > 0 {
            return Text(
                "^[\(candidate.total) chapter](inflect: true) \(dot) ^[\(candidate.origins) source](inflect: true)"
            )
        }
        return Text("No chapters \(dot) ^[\(candidate.origins) source](inflect: true)")
    }

    @ViewBuilder
    fileprivate var Empty: some View {
        if searchText.isEmpty {
            UnavailableView("No Obvious Match", systemImage: "arrow.triangle.merge") {
                Text(
                    "Nothing in your library shares a title or tracker with this series. Search for the one it belongs with."
                )
            }
        } else {
            UnavailableView.search(text: searchText)
        }
    }

    fileprivate var Skeleton: some View {
        VStack(spacing: dimensions.spacing.space8) {
            ForEach(0..<Layout.skeletonRows, id: \.self) { _ in
                LibrarySeriesRow(
                    title: "Placeholder series title",
                    detail: Text(verbatim: "00 chapters · 0 sources"),
                    style: .card
                )
            }
        }
        .redacted(reason: .placeholder)
        .padding(.horizontal, dimensions.screenMargin)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct MergeReview: View {
    let source: DetailsMerge.Side
    let target: DetailsMerge.Candidate
    let onMerge: (Int64) -> Void

    @Environment(\.dimensions) private var dimensions
    @State private var confirming = false
    @State private var committed = false

    private enum Layout {
        static let coverWidth: CGFloat = 96
        static let coverAspect: CGFloat = 11 / 16
        static let coverSample = CGSize(width: coverWidth, height: coverWidth / coverAspect)
        static let glyphWidth: CGFloat = 24
        static let titleLines = 2
        static let valueLines = 3
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                Pair

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("After Merging")
                    Outcomes
                }

                if !differences.isEmpty {
                    VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                        SectionHeader("What Is Kept")
                        KeptCard
                    }
                }

                Label {
                    Text(
                        "\"\(source.title)\" stops being its own entry once merged. This can't be undone."
                    )
                } icon: {
                    Image(systemName: "info.circle")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space16)
            .padding(.bottom, dimensions.spacing.space24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle("Review Merge")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            ActionSlab(icon: "arrow.triangle.merge", label: "Merge Series") {
                confirming = true
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space8)
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: committed)
        .alert("Merge Into \(target.title)?", isPresented: $confirming) {
            Button("Merge", role: .destructive) {
                committed = true
                onMerge(target.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its sources, chapters and progress move over. This can't be undone.")
        }
    }
}

extension MergeReview {
    fileprivate var Pair: some View {
        HStack(alignment: .top, spacing: dimensions.spacing.space12) {
            Pane(
                cover: source.cover, referer: source.referer, slug: source.sourceSlug,
                title: source.title,
                caption: "This series")

            Image(systemName: "arrow.right")
                .font(.title3)
                .fontWeight(.semibold)
                .foregroundStyle(.tertiary)
                .padding(.top, Layout.coverWidth / Layout.coverAspect / 2)
                .accessibilityHidden(true)

            Pane(
                cover: target.cover, referer: target.referer, slug: target.sourceSlug,
                title: target.title,
                caption: "In your library")
        }
        .frame(maxWidth: .infinity)
    }

    fileprivate func Pane(
        cover: URL?, referer: URL?, slug: String?, title: String, caption: String
    ) -> some View {
        VStack(spacing: dimensions.spacing.space8) {
            Color.clear
                .aspectRatio(Layout.coverAspect, contentMode: .fit)
                .frame(width: Layout.coverWidth)
                .overlay {
                    CoverImage(
                        url: cover, referer: referer, slug: slug, decode: .fill(Layout.coverSample))
                }
                .clipShape(.rect(cornerRadius: dimensions.radius.radius12, style: .continuous))

            VStack(spacing: dimensions.spacing.space2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(Layout.titleLines)

                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    fileprivate var Outcomes: some View {
        VStack(spacing: 0) {
            Outcome(
                "books.vertical", "Sources",
                value: Text("\(target.origins) → \(target.origins + source.origins)"))
            Divider().padding(.leading, Layout.glyphWidth + dimensions.spacing.space12)
            Outcome("list.number", "Chapters", value: Text("Listed together"))
            Divider().padding(.leading, Layout.glyphWidth + dimensions.spacing.space12)
            Outcome(
                "bookmark", "Progress",
                value: source.read > 0
                    ? Text("^[\(source.read) chapter](inflect: true) carried over")
                    : Text("Nothing to carry over"))
            Divider().padding(.leading, Layout.glyphWidth + dimensions.spacing.space12)
            Outcome("photo.on.rectangle", "Titles and Covers", value: Text("Added as choices"))
        }
        .padding(.horizontal, dimensions.spacing.space12)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
    }

    fileprivate func Outcome(_ glyph: String, _ label: String, value: Text) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: glyph)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: Layout.glyphWidth)

            Text(label)
                .font(.subheadline)

            Spacer(minLength: dimensions.spacing.space8)

            value
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
        .frame(minHeight: dimensions.touchTarget)
        .accessibilityElement(children: .combine)
    }

    fileprivate struct Field: Identifiable {
        let label: String
        let kept: String
        let dropped: String?

        var id: String { label }
    }

    fileprivate var differences: [Field] {
        func field(_ label: String, kept: String?, other: String?) -> Field? {
            let kept = kept?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let other = other?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !kept.isEmpty || !other.isEmpty, kept != other else { return nil }
            return Field(
                label: label, kept: kept.isEmpty ? "None" : kept,
                dropped: other.isEmpty ? nil : other)
        }

        return [
            field("Title", kept: target.title, other: source.title),
            field("Authors", kept: target.authors, other: source.authors),
            field("Reading Status", kept: target.status.label, other: source.status.label),
            field(
                "Publication", kept: target.publication.label, other: source.publication?.label),
            field(
                "Synopsis", kept: target.synopsis.map { String($0.toSynopsis().characters) },
                other: source.synopsis.map { String($0.toSynopsis().characters) }),
        ].compactMap { $0 }
    }

    fileprivate var KeptCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(differences.enumerated()), id: \.element.id) { index, field in
                if index > 0 { Divider() }

                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(field.label)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)

                    Text(field.kept)
                        .font(.subheadline)
                        .lineLimit(Layout.valueLines)

                    if let dropped = field.dropped {
                        Text("This series: \(dropped)")
                            .font(.footnote)
                            .foregroundStyle(.tertiary)
                            .lineLimit(Layout.valueLines)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, dimensions.spacing.space12)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, dimensions.spacing.space12)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
    }
}

extension DetailsMerge {
    struct Side: Hashable {
        let title: String
        let authors: String?
        let synopsis: String?
        let cover: URL?
        let referer: URL?
        let sourceSlug: String?
        let status: Status
        let publication: Publication?
        let origins: Int
        let read: Int
        let total: Int
    }

    typealias Candidate = DetailsComposer.Identity.Match
}
