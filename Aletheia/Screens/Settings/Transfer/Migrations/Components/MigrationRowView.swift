//
//  MigrationRowView.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI
import Tagged

private enum MigrationRowLayout {
    static let sourceIconSize: CGFloat = 20
    static let promptHeight: CGFloat = 64
    static let carouselVisible = 3
    static let tint: Double = 0.25
    static let actionFill: Double = 0.1
    static let savedCoverWidth: CGFloat = 64
    static let savedCoverAspect: CGFloat = 11 / 16
    static let savedCoverTarget = CGSize(
        width: savedCoverWidth, height: savedCoverWidth / savedCoverAspect)
    static let entryCoverWidth: CGFloat = 40
    static let skippedOpacity = 0.4
}

struct MigrationRowView<Entry: MigrationEntry, Saved: View>: View {
    let row: MigrationRow<Entry>
    let sourcesBySlug: [String: Source]
    let linkedLabel: String
    let saved: Saved
    let onSelect: (MigrationCandidate) -> Void
    let onSave: () -> Void
    let onSkip: () -> Void
    let onUnskip: () -> Void
    let onSearch: (String?) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingPicker = false
    @State private var searches = 0

    private var skipped: Bool {
        if case .skipped = row.outcome { true } else { false }
    }

    private var pickable: Bool {
        if case .found = row.match, row.outcome != .saved, !skipped { true } else { false }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Header

            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                if row.precheckMatched {
                    LinkedPrompt
                        .transition(.opacity)
                } else if row.covered {
                    CoveredPrompt
                        .transition(.opacity)
                } else {
                    switch row.match {
                    case .idle:
                        SearchPrompt
                            .transition(.opacity)

                    case .searching:
                        SearchingPrompt
                            .transition(.opacity)

                    case .found(let candidates, let selected):
                        if row.outcome == .saved {
                            SavedSummary(selected)
                                .transition(.opacity)
                        } else {
                            Results(candidates, selected: selected)
                                .transition(.opacity)
                        }

                    case .notFound:
                        NoMatchPrompt
                            .transition(.opacity)

                    case .failed(let reason):
                        FailurePrompt(reason)
                            .transition(.opacity)
                    }
                }
            }
            .disabled(skipped)
            .opacity(skipped ? MigrationRowLayout.skippedOpacity : 1)

            if let reason = row.outcome?.reason, !skipped {
                Text(reason)
                    .font(.caption2)
                    .foregroundStyle(.warningText)
                    .lineLimit(2)
            }

            if row.saving || row.canSave || row.canSkip || skipped {
                HStack(spacing: dimensions.spacing.space8) {
                    Spacer()
                    if skipped {
                        UnskipButton
                    } else if row.saving {
                        SaveButton
                    } else {
                        if row.canSkip {
                            SkipButton
                        }
                        if row.canSave {
                            SaveButton
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                }
            }
        }
        .animation(.settle, value: row.match)
        .animation(.settle, value: row.outcome)
        .animation(.settle, value: row.saving)
        .padding(dimensions.spacing.space12)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .sensoryFeedback(.impact(weight: .light), trigger: showingPicker) { _, opened in opened }
        .sensoryFeedback(.impact(weight: .light), trigger: searches)
        .sheet(isPresented: $showingPicker) {
            MigrationCandidatePicker(
                title: row.entry.title,
                candidates: row.match.candidates,
                selected: row.match.selected,
                sourcesBySlug: sourcesBySlug,
                searching: row.match == .searching,
                failure: row.match.failure,
                onSearch: { onSearch($0) },
                onSelect: onSelect
            )
        }
    }

    private var SaveButton: some View {
        HStack(spacing: dimensions.spacing.space8) {
            if row.saving {
                Spinner()
            } else {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.semibold))
            }
            Text(row.saving ? "Saving" : "Save")
                .font(.caption)
                .fontWeight(.semibold)
        }
        .foregroundStyle(row.canSave ? Palette.brandText : .secondary)
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space8)
        .background(
            row.canSave
                ? AnyShapeStyle(Palette.brand.opacity(MigrationRowLayout.tint))
                : AnyShapeStyle(.primary.opacity(MigrationRowLayout.actionFill)),
            in: .capsule
        )
        .contentShape(.capsule)
        .tappable(action: onSave)
        .disabled(!row.canSave)
    }

    private var SkipButton: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: "arrow.uturn.forward")
                .font(.caption.weight(.semibold))
            Text("Skip")
                .font(.caption)
                .fontWeight(.semibold)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space8)
        .background(
            .primary.opacity(MigrationRowLayout.actionFill),
            in: .capsule
        )
        .contentShape(.capsule)
        .tappable(action: onSkip)
    }

    private var UnskipButton: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: "xmark")
                .font(.caption.weight(.semibold))
            Text("Cancel")
                .font(.caption)
                .fontWeight(.semibold)
        }
        .foregroundStyle(Palette.dangerText)
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space8)
        .background(Palette.Tone.danger.subtle, in: .capsule)
        .contentShape(.capsule)
        .tappable(action: onUnskip)
        .accessibilityLabel("Cancel skip")
    }

    @ViewBuilder
    private var StatusIcon: some View {
        if row.precheckMatched {
            Image(systemName: "link.circle.fill")
                .foregroundStyle(.secondary)
                .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
        } else if row.saving {
            Image(systemName: "progress.indicator")
                .foregroundStyle(.secondary)
                .symbolEffect(.rotate, options: .repeat(.continuous), isActive: !reduceMotion)
                .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
        } else {
            switch (row.match, row.outcome) {
            case (_, .saved):
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.success)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            case (_, .failed):
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.warningText)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            case (.searching, nil):
                Image(systemName: "progress.indicator")
                    .foregroundStyle(.secondary)
                    .symbolEffect(.rotate, options: .repeat(.continuous), isActive: !reduceMotion)
                    .transition(reduceMotion ? .opacity : AnyTransition(.symbolEffect(.drawOn)))
            default:
                EmptyView()
            }
        }
    }

    private var LinkedPrompt: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: "link.circle.fill")
                .foregroundStyle(.secondary)
            Text(linkedLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: MigrationRowLayout.promptHeight)
    }

    private func SavedSummary(_ selected: MigrationCandidate?) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            SavedCover(selected?.stub.cover, slug: selected?.sourceSlug)

            saved

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func SavedCover(_ url: URL?, slug: String?) -> some View {
        Color.clear
            .aspectRatio(MigrationRowLayout.savedCoverAspect, contentMode: .fit)
            .frame(width: MigrationRowLayout.savedCoverWidth)
            .overlay {
                CoverImage(
                    url: url, slug: slug, downsampleSize: MigrationRowLayout.savedCoverTarget)
            }
            .clipShape(.rect(cornerRadius: dimensions.radius.radius12))
            .clipped()
    }

    private var SearchPrompt: some View {
        VStack(spacing: dimensions.spacing.space4) {
            Image(systemName: "magnifyingglass")
                .font(.title3)
                .foregroundStyle(Palette.brand)
            Text("Tap to Search")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: MigrationRowLayout.promptHeight)
        .contentShape(.rect)
        .tappable {
            searches += 1
            onSearch(nil)
        }
    }

    private var SearchingPrompt: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: dimensions.spacing.space8) {
                ForEach(0..<MigrationRowLayout.carouselVisible, id: \.self) { _ in
                    SourceCard()
                        .containerRelativeFrame(
                            .horizontal,
                            count: MigrationRowLayout.carouselVisible,
                            spacing: dimensions.spacing.space8
                        )
                }
            }
        }
        .scrollDisabled(true)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityLabel("Searching")
    }

    private var NoMatchPrompt: some View {
        UnavailableView("No Matches", systemImage: "magnifyingglass") {
            Text("None of the selected sources had a result for this title.")
        } actions: {
            DeadEndActions
        }
    }

    private var CoveredPrompt: some View {
        UnavailableView("Already Available", systemImage: "checkmark.circle") {
            Text("Already available on all selected sources.")
        }
    }

    private func FailurePrompt(_ reason: String) -> some View {
        UnavailableView("Couldn't Search", systemImage: "exclamationmark.triangle") {
            Text(reason)
        } actions: {
            DeadEndActions
        }
    }

    private var DeadEndActions: some View {
        Button("Try Again") {
            searches += 1
            onSearch(nil)
        }
    }

    private var Header: some View {
        HStack(spacing: dimensions.spacing.space12) {
            MigrationCover(
                url: row.entry.cover, sourceID: row.entry.coverSourceID,
                width: MigrationRowLayout.entryCoverWidth)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(row.entry.title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(2)

                if let subtitle = row.entry.subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            StatusIcon

            if pickable {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(.rect)
        .tappable { showingPicker = true }
        .disabled(!pickable)
    }

    private func Results(_ candidates: [MigrationCandidate], selected: MigrationCandidate?)
        -> some View
    {
        MigrationMatchView(
            candidates: candidates,
            selected: selected,
            sourcesBySlug: sourcesBySlug,
            onSelect: onSelect
        )
    }
}

struct MigrationSavedLabel: View {
    let label: String
    let source: String?

    @Environment(\.dimensions) private var dimensions

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
            Text(label)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.success)

            if let source {
                Text(source)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#if DEBUG
    private func previewRow(
        _ title: String,
        match: MigrationMatch = .idle,
        saving: Bool = false,
        outcome: MigrationOutcome? = nil,
        precheckMatched: Bool = false
    ) -> MigrationRow<SourceMigrationEntry> {
        MigrationRow(
            entry: SourceMigrationEntry(
                id: OriginRecord.ID(rawValue: Int64(abs(title.hashValue % 10_000))),
                seriesId: SeriesRecord.ID(rawValue: 1),
                title: title,
                cover: nil
            ),
            precheckMatched: precheckMatched,
            match: match,
            saving: saving,
            outcome: outcome
        )
    }

    private func previewCandidate(_ title: String, slug: String = "example") -> MigrationCandidate {
        MigrationCandidate(
            sourceSlug: slug,
            stub: SeriesStub(slug: title.lowercased(), title: title, cover: nil)
        )
    }

    private struct MigrationRowPreview: View {
        let row: MigrationRow<SourceMigrationEntry>

        var body: some View {
            MigrationRowView(
                row: row,
                sourcesBySlug: [:],
                linkedLabel: "Already Linked",
                saved: MigrationSavedLabel(label: "Moved", source: nil),
                onSelect: { _ in },
                onSave: {},
                onSkip: {},
                onUnskip: {},
                onSearch: { _ in }
            )
        }
    }

    #Preview("Match states") {
        let candidates = [
            previewCandidate("Vagabond"),
            previewCandidate("Vagabond Colour Edition", slug: "other"),
            previewCandidate("Vagabond Omnibus", slug: "third"),
        ]

        return ScrollView {
            VStack(spacing: 12) {
                MigrationRowPreview(row: previewRow("Waiting to search"))

                MigrationRowPreview(row: previewRow("Searching now", match: .searching))

                MigrationRowPreview(
                    row: previewRow(
                        "One candidate picked",
                        match: .found(candidates, selected: candidates[0])))

                MigrationRowPreview(
                    row: previewRow(
                        "Found but nothing picked", match: .found(candidates, selected: nil)))

                MigrationRowPreview(row: previewRow("Nothing found", match: .notFound))

                MigrationRowPreview(
                    row: previewRow(
                        "Search failed", match: .failed("The source did not answer.")))
            }
            .padding(16)
        }
    }

    #Preview("Outcomes") {
        let candidates = [previewCandidate("Vagabond")]

        return ScrollView {
            VStack(spacing: 12) {
                MigrationRowPreview(
                    row: previewRow(
                        "Saving", match: .found(candidates, selected: candidates[0]),
                        saving: true))

                MigrationRowPreview(
                    row: previewRow(
                        "Moved", match: .found(candidates, selected: candidates[0]),
                        outcome: .saved))

                MigrationRowPreview(
                    row: previewRow(
                        "Save failed", match: .found(candidates, selected: candidates[0]),
                        outcome: .failed("The source rejected the write.")))

                MigrationRowPreview(
                    row: previewRow(
                        "Skipped", match: .notFound, outcome: .skipped("No match on any source.")))

                MigrationRowPreview(
                    row: previewRow(
                        "Already attached", match: .found(candidates, selected: candidates[0]),
                        precheckMatched: true))
            }
            .padding(16)
        }
    }
#endif
