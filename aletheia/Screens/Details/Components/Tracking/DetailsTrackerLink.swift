//
//  DetailsTrackerLink.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Kingfisher
import SwiftUI

struct DetailsTrackerLink: View {
    let tracker: Tracker
    let seriesTitle: String
    let existing: DetailsTracking.Link?
    let adult: Bool
    let localProgress: Int
    let scoreFormat: ScoreFormat
    var onSearch: (String) async throws -> [TrackerCandidate]
    var onPrefetched: () async -> DetailsComposer.Tracking.Search? = { nil }
    var onLoadEntry: (Int64) async throws -> TrackerEntry
    var onCatchUp: (Int) -> Void
    var onPushLocal: () -> Void
    var onConflicts: () async -> [Int64: String]
    var onResolve: (String) async -> TrackerCandidate?
    var onCommit: (TrackerCandidate, TrackerUpdate) async throws -> Void
    var onUnlink: (Bool) -> Void
    var onCancel: () -> Void
    var reconciles: Bool = true

    @Environment(\.dimensions) private var dimensions

    @State private var query = ""
    @State private var results: [TrackerCandidate] = []
    @State private var opened: TrackerCandidate?
    @State private var phase: LoadPhase = .pending
    @State private var failure: Failure?
    @State private var search: Task<Void, Never>?
    @State private var conflicts: [Int64: String] = [:]
    @State private var seeded = false

    private enum Layout {
        static let coverWidth: CGFloat = 84
        static let coverAspect: CGFloat = 11 / 16
        static let border: CGFloat = 2
        static let titleLines = 3
        static let authorLines = 2
        static let synopsisLines = 2
        static let synopsisOpacity: Double = 0.7
        static let placeholderOpacity: Double = 0.1
        static let sidelinedOpacity: Double = 0.55
        static let settle: Animation = .smooth(duration: 0.2)
        static let debounce: Duration = .milliseconds(400)
    }

    var body: some View {
        NavigationStack {
            Content
                .searchable(
                    text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Search \(tracker.name)")
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .navigationTitle(existing == nil ? "Link to \(tracker.name)" : "Change Link")
                .navigationSubtitle(Text(subtitle))
                .navigationBarTitleDisplayMode(.inline)
                .containerBackground(.clear, for: .navigation)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel", action: onCancel)
                    }
                }
                .navigationDestination(item: $opened) { candidate in
                    DetailsTrackerCandidate(
                        tracker: tracker,
                        candidate: candidate,
                        localProgress: localProgress,
                        conflict: conflicts[candidate.id],
                        scoreFormat: scoreFormat,
                        reconciles: reconciles,
                        onLoad: { try await onLoadEntry(candidate.id) },
                        onCommit: onCommit,
                        onUnlink: onUnlink,
                        onCatchUp: onCatchUp,
                        onPushLocal: onPushLocal,
                        onClose: onCancel
                    )
                }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            query = seriesTitle

            if let prefetched = await onPrefetched() {
                conflicts = prefetched.conflicts
                results = prefetched.results
                phase = prefetched.results.isEmpty ? .empty : .content
            } else {
                conflicts = await onConflicts()
                await run(seriesTitle)
            }

            seeded = true
        }
        .onChange(of: query) { _, text in
            guard seeded else { return }
            schedule(text)
        }
    }

    private var subtitle: String {
        if let existing {
            return "Currently \(existing.remoteTitle)"
        }
        return seriesTitle
    }

    // MARK: Content

    private var Content: some View {
        ZStack {
            switch phase {
            case .content:
                Rows.transition(.opacity)
            case .empty:
                Nothing.transition(.opacity)
            case .failed:
                Unavailable.transition(.opacity)
            default:
                SheetSkeleton(rows: 5).transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .padding(.top, dimensions.spacing.space8)
    }

    private var Rows: some View {
        ScrollView {
            LazyVStack(spacing: dimensions.spacing.space8) {
                ForEach(results) { candidate in
                    Row(candidate)
                        .tappable { opened = candidate }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var Nothing: some View {
        ContentUnavailableView.search(text: query)
    }

    @ViewBuilder
    private var Unavailable: some View {
        if let failure {
            ContentUnavailableView {
                Label(failure.title, systemImage: "exclamationmark.triangle")
            } description: {
                Text(failure.message)
            } actions: {
                if failure.isRetryable {
                    Button("Try Again") { schedule(query, immediately: true) }
                        .buttonStyle(.glassProminent)
                }
            }
        }
    }

    private func Row(_ candidate: TrackerCandidate) -> some View {
        let clash = conflicts[candidate.id]
        let sidelined = clash != nil || candidate.isNovel

        return HStack(alignment: .top, spacing: dimensions.spacing.space12) {
            Cover(candidate)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                HStack(alignment: .top, spacing: dimensions.spacing.space8) {
                    Text(candidate.title)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .lineLimit(Layout.titleLines)
                        .multilineTextAlignment(.leading)
                        .layoutPriority(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Marks(candidate)
                }

                if let authors = candidate.authors, !authors.isEmpty {
                    Text(authors)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(.muted)
                        .lineLimit(Layout.authorLines)
                }

                if let synopsis = candidate.synopsis, !synopsis.isEmpty {
                    Text(synopsis)
                        .font(.caption2)
                        .foregroundStyle(Palette.muted.opacity(Layout.synopsisOpacity))
                        .lineLimit(Layout.synopsisLines)
                        .multilineTextAlignment(.leading)
                }

                Meta(candidate)

                if let clash {
                    HStack(alignment: .firstTextBaseline, spacing: dimensions.spacing.space4) {
                        Badge(text: "IN YOUR LIBRARY", tone: .neutral, size: .compact)

                        Text(clash)
                            .font(.caption2)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.top, dimensions.spacing.space2)
                }
            }

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.top, dimensions.spacing.space2)
        }
        .padding(dimensions.spacing.space12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(
            .regular.interactive(),
            in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
        )
        .contentShape(.rect)
        .opacity(sidelined ? Layout.sidelinedOpacity : 1)
        .accessibilityHint(hint(clash: clash, novel: candidate.isNovel))
    }

    private func hint(clash: String?, novel: Bool) -> String {
        var parts: [String] = []
        if let clash { parts.append("Already linked to \(clash).") }
        if novel { parts.append("Not a comic.") }
        parts.append("Opens this entry")
        return parts.joined(separator: " ")
    }

    @ViewBuilder
    private func Meta(_ candidate: TrackerCandidate) -> some View {
        let year = candidate.year
        let chapters = candidate.totalChapters.flatMap { $0 > 0 ? $0 : nil }

        Group {
            if let year, let chapters {
                Text("\(String(year)) · ^[\(chapters) chapter](inflect: true)")
            } else if let chapters {
                Text("^[\(chapters) chapter](inflect: true)")
            } else if let year {
                Text(String(year))
            }
        }
        .font(.caption2)
        .fontWeight(.medium)
        .foregroundStyle(.muted)
        .lineLimit(1)
        .padding(.top, dimensions.spacing.space2)
    }

    @ViewBuilder
    private func Marks(_ candidate: TrackerCandidate) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            if let format = candidate.format {
                Badge(text: format.uppercased(), tone: .warning, size: .compact)
            }

            if candidate.adult {
                Badge(text: "ADULT", tone: .danger, size: .compact)
            }

            if candidate.status != .Unknown {
                Badge(
                    text: candidate.status.label.uppercased(),
                    tone: tone(for: candidate.status),
                    size: .compact
                )
            }
        }
        .fixedSize()
    }

    private func tone(for publication: Publication) -> Palette.Tone {
        switch publication {
        case .Ongoing: .success
        case .Completed: .brand
        case .Hiatus: .warning
        case .Cancelled: .danger
        case .Unknown: .neutral
        }
    }

    private func Cover(_ candidate: TrackerCandidate) -> some View {
        KFImage(candidate.cover)
            .resizable()
            .placeholder {
                Rectangle().fill(.primary.opacity(Layout.placeholderOpacity))
            }
            .fade(duration: 0.2)
            .scaledToFill()
            .frame(
                width: Layout.coverWidth,
                height: Layout.coverWidth / Layout.coverAspect
            )
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8, style: .continuous))
    }

    // MARK: Searching

    private func schedule(_ text: String, immediately: Bool = false) {
        search?.cancel()
        search = Task {
            if !immediately {
                try? await Task.sleep(for: Layout.debounce)
                guard !Task.isCancelled else { return }
            }
            await run(text)
        }
    }

    private func run(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            phase = .empty
            return
        }

        phase = results.isEmpty ? .pending : phase
        failure = nil

        if Tracker.remoteId(in: trimmed) != nil {
            if let resolved = await onResolve(trimmed) {
                guard !Task.isCancelled else { return }
                results = [resolved]
                phase = .content
                return
            }
        }

        do {
            let found = try await onSearch(trimmed)
            guard !Task.isCancelled else { return }

            results = found
            phase = found.isEmpty ? .empty : .content
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            AppLog.shared.log("tracker search failed - \(error)", category: .trackers)
            failure = Failure(error, fallback: "Couldn't Search")
            phase = .failed
        }
    }
}
