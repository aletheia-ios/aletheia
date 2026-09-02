//
//  DetailsChapters.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Foundation
import SwiftUI
import Tagged

struct DetailsChapters: View {
    let chapters: [Chapter]
    var isFetching: Bool = false
    var cadence: DetailsComposer.Cadence?
    var hasFetched: Bool = true
    var sourceCount: Int = 0
    var canRefresh: Bool = true
    var showAllChapters: Bool = false
    var numbering: ChapterNumbering = .all
    var sort: ChapterSort = .numberDescending
    var onShowAllChapters: (Bool) -> Void
    var onNumbering: (ChapterNumbering) -> Void
    var onSort: (ChapterSort) -> Void
    var onSources: () -> Void
    var onScanlators: () -> Void
    var onLanguages: () -> Void
    var onDownloadUnread: () -> Void = {}
    var onDownloadAll: () -> Void = {}
    var onDeleteDownloads: () -> Void = {}
    var onDeleteRead: () -> Void = {}
    var onMark: (_ read: Bool, _ numbers: [Double]) -> Void
    var downloads: Compositor.Downloads?
    var onDownload: (_ id: Int64) -> Void = { _ in }
    var onCancelDownload: (_ id: Int64) -> Void = { _ in }
    var onDelete: (_ id: Int64) -> Void = { _ in }
    var onOpen: (Chapter) -> Void

    @Environment(\.dimensions) private var dimensions

    @State private var isExpanded = false
    @State private var filter = ChapterFilter()
    @State private var showingFilters = false

    private enum Layout {
        static let collapsedLimit = 8
        static let skeletonRows = 6
        static let skeletonBarHeight: CGFloat = 10
        static let skeletonMeta: [CGFloat] = [64, 6, 96, 6, 16]
        static let skeletonScanlator: CGFloat = 88
        static let sourceIconSize: CGFloat = 44
        static let newDayThreshold = 3
        static let progressHeight: CGFloat = 3
        static let titleLines = 2
        static let emptyStateHeight: CGFloat = 200
        static let finishedOpacity: Double = 0.5
        static let disabledOpacity: Double = 0.35
        static let fillOpacity: Double = 0.1
        static let ringWidth: CGFloat = 2
        static let ringTrackOpacity: Double = 0.3
        static let ringDuration: Double = 0.1
    }

    private enum DownloadPhase: Equatable {
        case idle
        case queued
        case downloading
        case failed
        case completed

        var tracked: Bool {
            self == .queued || self == .downloading
        }

        var label: String {
            switch self {
            case .idle: "Download"
            case .queued: "Waiting to download, tap to cancel"
            case .downloading: "Downloading, tap to cancel"
            case .failed: "Download failed, tap to retry"
            case .completed: "Downloaded"
            }
        }
    }

    var body: some View {
        let listing = listing

        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            Header(listing)
            Chapters(listing)
        }
        .sheet(isPresented: $showingFilters) {
            DetailsChapterFilters(
                filter: $filter,
                total: chapters.count,
                matching: { candidate in chapters.count(where: candidate.matches) },
                sources: ChapterFilter.sources(in: chapters),
                scanlators: ChapterFilter.scanlators(in: chapters),
                languages: ChapterFilter.languages(in: chapters)
            )
        }
        .animation(.settle, value: phase)
    }

    fileprivate struct Listing {
        let visible: [Chapter]
        let sorted: [Chapter]
        let displayed: [Chapter]
        let hasMore: Bool
    }

    private var listing: Listing {
        let visible = filter.isActive ? chapters.filter { filter.matches($0) } : chapters

        let sorted =
            switch sort {
            case .numberDescending: visible.sorted { $0.number > $1.number }
            case .numberAscending: visible.sorted { $0.number < $1.number }
            case .dateNewest: visible.sorted { $0.publishedDate > $1.publishedDate }
            case .dateOldest: visible.sorted { $0.publishedDate < $1.publishedDate }
            }

        return Listing(
            visible: visible,
            sorted: sorted,
            displayed: isExpanded ? sorted : Array(sorted.prefix(Layout.collapsedLimit)),
            hasMore: visible.count > Layout.collapsedLimit
        )
    }

    private var isPending: Bool {
        chapters.isEmpty && (isFetching || !hasFetched)
    }

    fileprivate var phase: LoadPhase {
        if !chapters.isEmpty { .content } else if isPending { .pending } else { .empty }
    }
}

extension DetailsChapters {
    private func Header(_ listing: Listing) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            SectionHeader("Chapters")

            if let cadence {
                DetailsCadence(
                    display: cadence.current.display,
                    force: cadence.canForce
                        ? (glyph: cadence.forceGlyph, action: { cadence.force() })
                        : nil
                )
                .padding(.bottom, dimensions.spacing.space4)
            }

            HStack(spacing: dimensions.spacing.space8) {
                Count(listing)

                SortChip

                Spacer(minLength: 0)

                Visibility

                Filters
            }
        }
    }

    private var Visibility: some View {
        HStack(spacing: dimensions.spacing.space4) {
            Icon("line.3.horizontal.decrease")

            if filter.isActive {
                Text("\(filter.count)")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.brandText)
                    .monospacedDigit()
                    .padding(.trailing, dimensions.spacing.space12)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .chipBackground(Layout.fillOpacity)
        .contentShape(.capsule)
        .tappable { showingFilters = true }
        .animation(.settle, value: filter)
        .accessibilityLabel("Chapter filters")
    }

    private var Filters: some View {
        Menu {
            Section("Priority") {
                Button(action: onLanguages) {
                    Label("Languages", systemImage: "translate")
                }

                Button(action: onSources) {
                    Label("Sources", systemImage: "plus.square.dashed")
                }
                .disabled(sourceCount <= 1)

                Button(action: onScanlators) {
                    Label("Scanlators", systemImage: "person.2")
                }
            }

            Section("Downloads") {
                Button(action: onDownloadAll) {
                    Label("Download All", systemImage: "arrow.down.circle.fill")
                }
                .disabled(!canRefresh)

                Button(action: onDownloadUnread) {
                    Label("Download Unread", systemImage: "arrow.down.circle")
                }
                .disabled(!canRefresh)

                Button(role: .destructive, action: onDeleteRead) {
                    Label("Delete Read", systemImage: "checkmark.circle.badge.xmark")
                }

                Button(role: .destructive, action: onDeleteDownloads) {
                    Label("Delete All", systemImage: "trash")
                }
            }

            Section("Progress") {
                Button {
                    onMark(true, chapters.map(\.number))
                } label: {
                    Label("Mark All as Read", systemImage: "checkmark.circle.fill")
                }

                Button {
                    onMark(false, chapters.map(\.number))
                } label: {
                    Label("Mark All as Unread", systemImage: "x.circle.fill")
                }
            }
        } label: {
            Icon("ellipsis")
                .chipBackground(Layout.fillOpacity)
                .contentShape(.capsule)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Chapter settings")
    }

    private func Icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.subheadline)
            .fontWeight(.medium)
            .foregroundStyle(.muted)
            .padding(.horizontal, dimensions.spacing.space16)
            .frame(height: dimensions.touchTarget)
    }

    @ViewBuilder
    private func Count(_ listing: Listing) -> some View {
        Group {
            if isPending {
                Text("Loading chapters")
            } else {
                Text("^[\(listing.visible.count) chapter](inflect: true)")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.muted)
        .contentTransition(.numericText())
        .animation(.settle, value: phase)
    }

    private var SortChip: some View {
        Menu {
            Section("Sort") {
                Picker("Sort", selection: Binding(get: { sort }, set: onSort)) {
                    ForEach(ChapterSort.allCases, id: \.self) { option in
                        Text(option.label)
                            .tag(option)
                    }
                }
            }

            Section("Display") {
                Toggle("Every Source", isOn: Binding(get: { showAllChapters }, set: onShowAllChapters))

                Menu {
                    Picker(
                        "Numbering", selection: Binding(get: { numbering }, set: onNumbering)
                    ) {
                        ForEach(ChapterNumbering.allCases, id: \.self) { option in
                            Text(option.label)
                                .tag(option)
                        }
                    }
                } label: {
                    Text(showAllChapters ? "Numbering" : "Numbering · \(numbering.short)")
                }
                .disabled(showAllChapters)
            }
        } label: {
            HStack(spacing: dimensions.spacing.space4) {
                Text(chipLabel)
                Image(systemName: "chevron.down")
                    .font(.caption2)
                    .fontWeight(.bold)
            }
            .font(.subheadline)
            .fontWeight(.medium)
            .foregroundStyle(.muted)
            .lineLimit(1)
            .padding(.horizontal, dimensions.spacing.space12)
            .frame(height: dimensions.touchTarget)
            .chipBackground(Layout.fillOpacity)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Chapter sort and display")
    }

    private var chipLabel: String {
        if showAllChapters { return "\(sort.short) · Every source" }
        return "\(sort.short) · \(numbering.short)"
    }
}

extension View {
    fileprivate func chipBackground(_ opacity: Double) -> some View {
        background(.primary.opacity(opacity), in: .capsule)
    }
}

extension DetailsChapters {
    private func Chapters(_ listing: Listing) -> some View {
        Group {
            switch phase {
            case .pending:
                Skeleton
                    .transition(.opacity)

            case .empty, .failed:
                EmptyState
                    .transition(.opacity)

            case .content where listing.visible.isEmpty:
                Group {
                    if chapters.allSatisfy(\.finished) {
                        AllRead
                    } else {
                        NoMatches
                    }
                }
                .transition(.opacity)

            case .content:
                LazyVStack(spacing: 0) {
                    ForEach(listing.displayed) { chapter in
                        Divider()
                        Row(chapter)
                            .contextMenu { RowMenu(chapter, in: listing.sorted) }
                    }

                    if listing.hasMore {
                        ExpandToggle(listing)
                    }
                }
                .transition(.opacity)
            }
        }
    }

    private var Skeleton: some View {
        LazyVStack(spacing: 0) {
            ForEach(0..<Layout.skeletonRows, id: \.self) { _ in
                Divider()
                SkeletonRow
            }
        }
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var SkeletonRow: some View {
        HStack(alignment: .center, spacing: dimensions.spacing.space12) {
            RoundedRectangle(cornerRadius: dimensions.radius.radius8)
                .fill(.primary.opacity(Layout.fillOpacity))
                .frame(width: Layout.sourceIconSize, height: Layout.sourceIconSize)

            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                HStack(spacing: dimensions.spacing.space4) {
                    ForEach(Array(Layout.skeletonMeta.enumerated()), id: \.offset) { _, width in
                        Bar(width)
                    }
                    Spacer(minLength: 0)
                }

                Bar(nil)
                Bar(Layout.skeletonScanlator)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, dimensions.spacing.space12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .shimmer()
    }

    private func Bar(_ width: CGFloat?) -> some View {
        Capsule()
            .fill(.primary.opacity(Layout.fillOpacity))
            .frame(maxWidth: width ?? .infinity, alignment: .leading)
            .frame(height: Layout.skeletonBarHeight)
    }

    private var EmptyState: some View {
        ContentUnavailableView(
            hasFetched ? "No Chapters" : "No Chapters Yet",
            systemImage: hasFetched ? "book.closed" : "arrow.clockwise",
            description: hasFetched
                ? Text("No source has chapters for this series.")
                : Text("This series hasn't been checked for chapters yet. Pull down to refresh.")
        )
        .frame(height: Layout.emptyStateHeight)
    }

    private var AllRead: some View {
        ContentUnavailableView(
            "All Caught Up",
            systemImage: "checkmark.circle",
            description: Text("Every chapter here is marked read.")
        )
        .frame(height: Layout.emptyStateHeight)
    }

    private var NoMatches: some View {
        ContentUnavailableView {
            Label("No Matching Chapters", systemImage: "line.3.horizontal.decrease")
        } description: {
            Text("This series has chapters, but none of them match the filters you've set.")
        } actions: {
            Button("Clear Filters") {
                withAnimation(.settle) { filter.clear() }
            }
            .buttonStyle(.glassProminent)
        }
        .frame(height: Layout.emptyStateHeight)
    }

    private func ExpandToggle(_ listing: Listing) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .contentTransition(.symbolEffect(.replace))
            Text(isExpanded ? "Show Less" : "Show All \(listing.visible.count) Chapters")
        }
        .font(.subheadline)
        .foregroundStyle(.brand)
        .frame(maxWidth: .infinity)
        .padding(dimensions.spacing.space16)
        .background(
            Palette.brand.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius8)
        )
        .padding(.top, dimensions.spacing.space8)
        .tappable {
            withAnimation { isExpanded.toggle() }
        }
    }

    private func Row(_ chapter: Chapter) -> some View {
        HStack(alignment: .center, spacing: dimensions.spacing.space12) {
            SourceIcon(chapter)
            Details(chapter)
            Storage(chapter)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func Storage(_ chapter: Chapter) -> some View {
        let download = downloads?.index[ChapterRecord.ID(rawValue: chapter.id)]
        let state = state(for: chapter, download)
        let fraction = download?.fraction ?? 0

        return ZStack {
            Circle()
                .stroke(lineWidth: Layout.ringWidth)
                .foregroundStyle(.brand)
                .opacity(state.tracked ? Layout.ringTrackOpacity : 0)

            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    style: StrokeStyle(
                        lineWidth: Layout.ringWidth, lineCap: .round, lineJoin: .round)
                )
                .foregroundStyle(.brand)
                .rotationEffect(.degrees(-90))
                .opacity(state == .downloading ? 1 : 0)
                .animation(.linear(duration: Layout.ringDuration), value: fraction)

            Glyph(state)
        }
        .frame(width: dimensions.size.icon20, height: dimensions.size.icon20)
        .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
        .opacity(state == .idle && !chapter.canRead ? Layout.disabledOpacity : 1)
        .contentShape(.rect)
        .tappable { act(state, on: chapter) }
        .disabled(state == .completed || (state == .idle && !chapter.canRead))
        .accessibilityLabel(state.label)
        .animation(.settle, value: state)
    }

    @ViewBuilder
    private func Glyph(_ state: DownloadPhase) -> some View {
        Group {
            switch state {
            case .idle:
                Image(systemName: "arrow.down.circle")
                    .foregroundStyle(.muted)

            case .queued:
                Image(systemName: "clock.fill")
                    .foregroundStyle(.brand)

            case .downloading:
                Image(systemName: "stop.fill")
                    .font(.caption2)
                    .foregroundStyle(.brand)

            case .failed:
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.danger)

            case .completed:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.success)
            }
        }
        .font(.title3)
        .contentTransition(.symbolEffect(.replace))
    }

    private func state(for chapter: Chapter, _ download: Download?) -> DownloadPhase {
        if chapter.downloaded { return .completed }

        guard let download else { return .idle }

        switch download.state {
        case .queued, .preparing: return .queued
        case .downloading: return .downloading
        case .failed: return .failed
        }
    }

    private func act(_ state: DownloadPhase, on chapter: Chapter) {
        switch state {
        case .idle, .failed: onDownload(chapter.id)
        case .queued, .downloading: onCancelDownload(chapter.id)
        case .completed: break
        }
    }

    @ViewBuilder
    private func RowMenu(_ chapter: Chapter, in sorted: [Chapter]) -> some View {
        Link(destination: chapter.url) {
            Label("Open in Browser", systemImage: "safari")
        }

        Button {
            UIPasteboard.general.string = chapter.url.absoluteString
        } label: {
            Label("Copy Link", systemImage: "doc.on.doc")
        }

        Divider()

        ControlGroup {
            Button {
                onMark(true, [chapter.number])
            } label: {
                Label("Mark as Read", systemImage: "book.closed")
            }
            .disabled(chapter.finished)

            Button {
                onMark(true, numbers(above: chapter, in: sorted))
            } label: {
                Label("Read Above", systemImage: "arrow.up.square.fill")
            }

            Button {
                onMark(true, numbers(below: chapter, in: sorted))
            } label: {
                Label("Read Below", systemImage: "arrow.down.square.fill")
            }
        }

        ControlGroup {
            Button {
                onMark(false, [chapter.number])
            } label: {
                Label("Mark as Unread", systemImage: "book")
            }
            .disabled(chapter.progress == 0)

            Button {
                onMark(false, numbers(above: chapter, in: sorted))
            } label: {
                Label("Unread Above", systemImage: "arrow.up.square")
            }

            Button {
                onMark(false, numbers(below: chapter, in: sorted))
            } label: {
                Label("Unread Below", systemImage: "arrow.down.square")
            }
        }

        ControlGroup {
            Button {
                onDownload(chapter.id)
            } label: {
                Label("Download", systemImage: "arrow.down.circle.dotted")
            }
            .disabled(!chapter.canRead || chapter.downloaded || queued(chapter))

            Button {
                enqueue(slice(above: chapter, in: sorted))
            } label: {
                Label("Download Above", systemImage: "arrow.up.circle")
            }
            .disabled(enqueueable(slice(above: chapter, in: sorted)).isEmpty)

            Button {
                enqueue(slice(below: chapter, in: sorted))
            } label: {
                Label("Download Below", systemImage: "arrow.down.circle")
            }
            .disabled(enqueueable(slice(below: chapter, in: sorted)).isEmpty)
        }

        ControlGroup {
            Button(role: .destructive) {
                onDelete(chapter.id)
            } label: {
                Label("Delete Download", systemImage: "trash")
            }
            .disabled(!chapter.downloaded)

            Button(role: .destructive) {
                remove(slice(above: chapter, in: sorted))
            } label: {
                Label("Delete Above", systemImage: "arrow.up.to.line")
            }
            .disabled(!slice(above: chapter, in: sorted).contains(where: \.downloaded))

            Button(role: .destructive) {
                remove(slice(below: chapter, in: sorted))
            } label: {
                Label("Delete Below", systemImage: "arrow.down.to.line")
            }
            .disabled(!slice(below: chapter, in: sorted).contains(where: \.downloaded))
        }

    }

    private func queued(_ chapter: Chapter) -> Bool {
        downloads?.index[ChapterRecord.ID(rawValue: chapter.id)] != nil
    }

    private func enqueueable(_ chapters: [Chapter]) -> [Chapter] {
        chapters.filter { $0.canRead && !$0.downloaded }
    }

    private func enqueue(_ chapters: [Chapter]) {
        for chapter in enqueueable(chapters) { onDownload(chapter.id) }
    }

    private func remove(_ chapters: [Chapter]) {
        for chapter in chapters where chapter.downloaded { onDelete(chapter.id) }
    }

    private func slice(above chapter: Chapter, in sorted: [Chapter]) -> [Chapter] {
        guard let index = sorted.firstIndex(where: { $0.id == chapter.id }) else {
            return [chapter]
        }
        return Array(sorted[...index])
    }

    private func slice(below chapter: Chapter, in sorted: [Chapter]) -> [Chapter] {
        guard let index = sorted.firstIndex(where: { $0.id == chapter.id }) else {
            return [chapter]
        }
        return Array(sorted[index...])
    }

    private func numbers(above chapter: Chapter, in sorted: [Chapter]) -> [Double] {
        slice(above: chapter, in: sorted).map(\.number)
    }

    private func numbers(below chapter: Chapter, in sorted: [Chapter]) -> [Double] {
        slice(below: chapter, in: sorted).map(\.number)
    }

    @ViewBuilder
    private func SourceIcon(_ chapter: Chapter) -> some View {
        if let icon = chapter.sourceIcon {
            Image(icon)
                .resizable()
                .scaledToFit()
                .frame(width: Layout.sourceIconSize, height: Layout.sourceIconSize)
                .clipShape(.rect(cornerRadius: dimensions.radius.radius8))
        } else {
            RoundedRectangle(cornerRadius: dimensions.radius.radius8)
                .fill(.primary.opacity(Layout.fillOpacity))
                .frame(width: Layout.sourceIconSize, height: Layout.sourceIconSize)
                .shimmer()
        }
    }

    private func Details(_ chapter: Chapter) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            Meta(chapter)

            Text(chapter.title.isEmpty ? "Chapter \(number(chapter.number))" : chapter.title)
                .font(.subheadline)
                .fontWeight(.semibold)
                .lineLimit(Layout.titleLines)
                .multilineTextAlignment(.leading)

            Text(chapter.scanlator)
                .font(.caption)
                .foregroundStyle(.muted)
                .lineLimit(1)

            if chapter.progress > 0 && !chapter.finished {
                ProgressView(value: chapter.progress)
                    .tint(.brand)
                    .frame(height: Layout.progressHeight)
                    .clipShape(.capsule)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, dimensions.spacing.space12)
        .opacity(chapter.finished || !chapter.canRead ? Layout.finishedOpacity : 1)
        .contentShape(.rect)
        .tappable { onOpen(chapter) }
        .disabled(!chapter.canRead)
    }

    private func Meta(_ chapter: Chapter) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            Text("Chapter \(number(chapter.number))")

            if let published = chapter.publishedDate.relative() {
                Separator
                Text(published)
                    .lineLimit(1)
                    .foregroundStyle(.muted)
            }

            Separator
            Text(chapter.language.flag)

            if isNew(chapter) {
                Badge(text: "NEW", size: .compact)
            }
        }
        .font(.caption)
    }

    private var Separator: some View {
        Text("•")
            .foregroundStyle(.muted)
    }

    private func isNew(_ chapter: Chapter) -> Bool {
        let cutoff = Calendar.current.date(byAdding: .day, value: -Layout.newDayThreshold, to: .now)
        guard let cutoff else { return false }
        return chapter.publishedDate >= cutoff
    }

    private func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }
}

extension DetailsChapters {
    typealias Chapter = DetailsComposer.Chapters.Row
}
