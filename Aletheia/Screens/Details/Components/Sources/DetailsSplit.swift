//
//  DetailsSplit.swift
//  Aletheia
//
//  Created by Angelo Carasig on 3/10/2026.
//

import SwiftUI

struct DetailsSplit: View {
    let origin: DetailsComposer.Sources.Origin
    let series: String
    let cover: URL?
    let referer: URL?
    let sourceSlug: String?
    var onPrepare: () async throws -> Preview
    var onSplit: (DetailsComposer.Split) async throws -> Void

    @Environment(\.dimensions) private var dimensions
    @State private var preview: Preview?
    @State private var failure: Failure?
    @State private var commitFailure: Failure?
    @State private var confirming = false
    @State private var committing = false
    @State private var committed = false

    private enum Layout {
        static let coverWidth: CGFloat = 96
        static let coverAspect: CGFloat = 11 / 16
        static let coverSample = CGSize(width: coverWidth, height: coverWidth / coverAspect)
        static let glyphWidth: CGFloat = 24
        static let titleLines = 2
        static let skeletonCards = 3
        static let skeletonHeight: CGFloat = 120
    }

    private var phase: LoadPhase {
        if preview != nil { .content } else if failure != nil { .failed } else { .pending }
    }

    var body: some View {
        ZStack(alignment: .top) {
            switch phase {
            case .content:
                if let preview {
                    Review(preview)
                        .transition(.opacity)
                }
            case .failed:
                Unavailable
                    .transition(.opacity)
            default:
                Skeleton
                    .transition(.opacity)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .animation(.settle, value: phase)
        .navigationTitle("Split into New Series")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if preview != nil {
                ActionSlab(
                    icon: "arrow.triangle.branch", label: "Split Series", isLoading: committing
                ) {
                    confirming = true
                }
                .disabled(committing)
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.bottom, dimensions.spacing.space8)
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: committed)
        .alert("Split \(origin.label) Out?", isPresented: $confirming) {
            Button("Split", role: .destructive) { commit() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "It becomes its own series in your library, taking its chapters and progress with it."
            )
        }
        .alert(
            commitFailure?.title ?? "",
            isPresented: Binding(
                get: { commitFailure != nil }, set: { if !$0 { commitFailure = nil } })
        ) {
            Button("OK", role: .cancel) { commitFailure = nil }
        } message: {
            Text(commitFailure?.message ?? "")
        }
        .task { await load() }
    }

    private func load() async {
        failure = nil
        do {
            preview = try await onPrepare()
        } catch {
            failure = Failure(error, fallback: "Couldn't Check Sources")
        }
    }

    private func commit() {
        guard let preview else { return }
        committing = true
        committed = true

        Task {
            defer { committing = false }
            do {
                try await onSplit(preview.split)
            } catch {
                commitFailure = Failure(error, fallback: "Couldn't Split Series")
            }
        }
    }
}

extension DetailsSplit {
    fileprivate func Review(_ preview: Preview) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                Pair(preview)

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("After Splitting")
                    Outcomes(preview)
                }

                if !preview.leaving.isEmpty || !preview.tags.isEmpty {
                    VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                        SectionHeader("Leaves \(series)")
                        Values(preview.leaving + preview.tags)
                    }
                }

                if !preview.shared.isEmpty {
                    VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                        SectionHeader("Kept on Both")
                        Values(preview.shared)
                    }
                }

                if !preview.split.unchecked.isEmpty {
                    Note(
                        "exclamationmark.triangle",
                        "\(preview.split.unchecked.formatted(.list(type: .and))) couldn't be checked, so anything they might also supply remains on this series."
                    )
                }

                Note("info.circle", "This can't be undone.")
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space16)
            .padding(.bottom, dimensions.spacing.space24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    fileprivate func Pair(_ preview: Preview) -> some View {
        HStack(alignment: .top, spacing: dimensions.spacing.space12) {
            Pane(
                cover: cover, referer: referer, slug: sourceSlug, title: series,
                caption: "This series")

            Image(systemName: "arrow.right")
                .font(.title3)
                .fontWeight(.semibold)
                .foregroundStyle(.tertiary)
                .padding(.top, Layout.coverWidth / Layout.coverAspect / 2)
                .accessibilityHidden(true)

            Pane(
                cover: preview.cover, referer: nil, slug: origin.sourceSlug, title: preview.title,
                caption: "New from \(preview.name)")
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

    fileprivate func Outcomes(_ preview: Preview) -> some View {
        VStack(spacing: 0) {
            Outcome(
                "list.number", "Chapters",
                value: Text("^[\(preview.chapters) chapter](inflect: true)"))
            Divider().padding(.leading, Layout.glyphWidth + dimensions.spacing.space12)
            Outcome(
                "bookmark", "Progress",
                value: preview.furthest.map { Text("Read through \($0.formatted())") }
                    ?? Text("Nothing to carry over"))
            Divider().padding(.leading, Layout.glyphWidth + dimensions.spacing.space12)
            Outcome("square.stack", "Collections and Tracking", value: Text("Starts fresh"))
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

    fileprivate func Values(_ values: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                if index > 0 { Divider() }

                Text(value)
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, dimensions.spacing.space12)
            }
        }
        .padding(.horizontal, dimensions.spacing.space12)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
    }

    fileprivate func Note(_ glyph: String, _ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: glyph)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    fileprivate var Unavailable: some View {
        UnavailableView(failure?.title ?? "", systemImage: "exclamationmark.triangle") {
            Text(failure?.message ?? "")
        } actions: {
            Button("Try Again") { Task { await load() } }
        }
    }

    fileprivate var Skeleton: some View {
        VStack(spacing: dimensions.spacing.space16) {
            ForEach(0..<Layout.skeletonCards, id: \.self) { _ in
                Palette.surface
                    .frame(height: Layout.skeletonHeight)
                    .clipShape(.rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
            }
        }
        .padding(.horizontal, dimensions.screenMargin)
        .padding(.top, dimensions.spacing.space16)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension DetailsSplit {
    typealias Preview = DetailsComposer.Split.Preview
}
