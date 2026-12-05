//
//  DetailsChapters.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Foundation
import SwiftUI
import Tagged

struct DetailsChapters: View {
    let chapters: [Chapter]
    var isFetching: Bool = false
    var cadence: DetailsComposer.Cadence.State = .none
    var isForcing: Bool = false
    var forceGlyph: String?
    var onForce: () -> Void = {}
    var hasFetched: Bool = true
    var sourceCount: Int = 0
    var showAllChapters: Bool = false
    var numbering: ChapterNumbering = .all
    var sort: ChapterSort = .numberDescending
    var continueFrom: Int64?
    var onShowAllChapters: (Bool) -> Void
    var onNumbering: (ChapterNumbering) -> Void
    var onSort: (ChapterSort) -> Void
    var onSources: () -> Void
    var onScanlators: () -> Void
    var onLanguages: () -> Void
    var onMark: (_ read: Bool, _ numbers: [Double]) -> Void
    var downloads: Compositor.Downloads?
    var onDownload: (_ id: Int64) -> Void = { _ in }
    var onCancelDownload: (_ id: Int64) -> Void = { _ in }
    var onDelete: (_ id: Int64) -> Void = { _ in }
    var onOpen: (Chapter) -> Void

    @Environment(\.dimensions) private var dimensions

    @State private var isExpanded = false
    @State private var swipeOpen: Int64?
    @State private var showingAbove = false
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
        static let pillHeight: CGFloat = 36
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
                numbering: numbering,
                numberingLocked: showAllChapters,
                onNumbering: onNumbering,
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
        let above: Int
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

        let anchor = DetailsComposer.Chapters.anchor(continueFrom, in: chapters, visible: visible)
        let window = DetailsComposer.Chapters.preview(
            sorted, from: anchor, ascending: sort.ascending, limit: Layout.collapsedLimit)
        let above = isExpanded || showingAbove ? 0 : window.lowerBound

        return Listing(
            visible: visible,
            sorted: sorted,
            displayed: isExpanded ? sorted : Array(sorted[above..<window.upperBound]),
            above: above,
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
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Chapters")

            HStack(spacing: dimensions.spacing.space8) {
                SortPill

                Spacer(minLength: 0)

                PriorityPill

                FilterPill
            }
        }
    }

    private var PriorityPill: some View {
        Menu {
            Toggle(
                "Show Duplicates", isOn: Binding(get: { showAllChapters }, set: onShowAllChapters))

            Section("Priority") {
                Button(action: onSources) {
                    Label("Sources", systemImage: "plus.square.dashed")
                }
                .disabled(sourceCount <= 1)

                Button(action: onScanlators) {
                    Label("Scanlators", systemImage: "person.2")
                }

                Button(action: onLanguages) {
                    Label("Languages", systemImage: "translate")
                }
            }
        } label: {
            HStack(spacing: dimensions.spacing.space4) {
                Image(systemName: "list.number")
                    .font(.caption)
                    .fontWeight(.semibold)

                Text("Priority")
            }
            .pill(Layout.pillHeight, dimensions.spacing.space12)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Chapter priority")
    }

    private var numberingHides: Bool {
        numbering != .all && !showAllChapters
    }

    private var hiddenCount: Int {
        filter.count + (numberingHides ? 1 : 0)
    }

    private var FilterPill: some View {
        let active = hiddenCount > 0

        return HStack(spacing: dimensions.spacing.space4) {
            Image(
                systemName: active
                    ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease"
            )
            .contentTransition(.symbolEffect(.replace))

            Text("Filter")

            if active {
                Text("\(hiddenCount)")
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .foregroundStyle(active ? AnyShapeStyle(.brandText) : AnyShapeStyle(.muted))
        .pill(Layout.pillHeight, dimensions.spacing.space12, tone: active ? .brand : nil)
        .tappable { showingFilters = true }
        .animation(.settle, value: hiddenCount)
        .accessibilityLabel("Chapter filters")
        .accessibilityValue(active ? "\(hiddenCount) active" : "None")
    }

    private var SortPill: some View {
        Menu {
            Picker("Sort", selection: Binding(get: { sort }, set: onSort)) {
                ForEach(ChapterSort.allCases, id: \.self) { option in
                    Text(option.label)
                        .tag(option)
                }
            }
        } label: {
            HStack(spacing: dimensions.spacing.space4) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.caption)
                    .fontWeight(.semibold)

                Text(sort.label)
                    .lineLimit(1)
                    .contentTransition(.opacity)
            }
            .pill(Layout.pillHeight, dimensions.spacing.space12)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .animation(.settle, value: sort)
        .accessibilityLabel("Sort chapters")
        .accessibilityValue(sort.label)
    }
}

private struct ListToggle: ViewModifier {
    @Environment(\.dimensions) private var dimensions

    func body(content: Content) -> some View {
        content
            .font(.subheadline)
            .foregroundStyle(.brand)
            .frame(maxWidth: .infinity)
            .padding(dimensions.spacing.space16)
            .background(
                Palette.brand.opacity(Pill.bannerFill),
                in: .rect(cornerRadius: dimensions.radius.radius8)
            )
    }
}

private enum Pill {
    static let bannerFill: Double = 0.1
    static let fillOpacity: Double = 0.05
    static let borderOpacity: Double = 0.2
    static let border: CGFloat = 0.5
}

extension View {
    fileprivate func pill(_ height: CGFloat, _ padding: CGFloat, tone: Palette.Tone? = nil)
        -> some View
    {
        font(.subheadline)
            .foregroundStyle(.muted)
            .padding(.horizontal, padding)
            .frame(height: height)
            .background(
                tone.map { AnyShapeStyle($0.subtle) }
                    ?? AnyShapeStyle(.primary.opacity(Pill.fillOpacity)),
                in: .capsule
            )
            .overlay {
                if let tone {
                    Capsule().strokeBorder(
                        tone.text.opacity(Pill.borderOpacity), lineWidth: Pill.border)
                }
            }
            .contentShape(.capsule)
    }
}

struct SwipeAction {
    let title: LocalizedStringKey
    let systemImage: String
    var destructive = false
    let handler: () -> Void
}

private struct HorizontalPan: UIGestureRecognizerRepresentable {
    let onChange: (CGFloat) -> Void
    let onEnd: (_ translation: CGFloat, _ velocity: CGFloat) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator

        return pan
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let translation = recognizer.translation(in: recognizer.view).x

        switch recognizer.state {
        case .changed:
            onChange(translation)
        case .ended:
            onEnd(translation, recognizer.velocity(in: recognizer.view).x)
        case .cancelled, .failed:
            onEnd(translation, 0)
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)

            return abs(velocity.x) > abs(velocity.y)
        }
    }
}

private struct SwipeActions: ViewModifier {
    let id: Int64
    @Binding var open: Int64?
    let leading: SwipeAction?
    let trailingActions: () -> [SwipeAction]

    private var trailing: [SwipeAction] { trailingActions() }

    @State private var offset: CGFloat = 0
    @State private var settled: CGFloat = 0
    @State private var fired = 0
    @State private var rowWidth: CGFloat = 0
    @State private var committed = false

    private let pillHeight: CGFloat = 48
    private let gap: CGFloat = 8

    private func reveal(_ count: Int) -> CGFloat { count > 1 ? CGFloat(count) * 84 : 112 }
    private func pillWidth(_ count: Int) -> CGFloat { count > 1 ? 72 : 88 }
    private func commitAt(_ count: Int) -> CGFloat { max(rowWidth * 0.5, reveal(count) * 1.5) }

    func body(content: Content) -> some View {
        ZStack {
            if let leading, offset > 0 {
                Reveal(leading, width: offset, pill: pillWidth(1), isCommit: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !trailing.isEmpty, offset < 0 {
                HStack(spacing: 0) {
                    ForEach(Array(trailing.enumerated()), id: \.offset) { index, action in
                        let isCommit = index == trailing.count - 1

                        Reveal(
                            action,
                            width: committed
                                ? (isCommit ? -offset : 0) : -offset / CGFloat(trailing.count),
                            pill: pillWidth(trailing.count),
                            isCommit: isCommit
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }

            content
                .overlay {
                    if settled != 0 {
                        Color.clear
                            .contentShape(.rect)
                            .onTapGesture { open = nil }
                    }
                }
                .offset(x: offset)
                .gesture(HorizontalPan(onChange: dragged, onEnd: released))
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            rowWidth = $0
        }
        .onChange(of: open) { _, now in
            if now != id { close() }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: committed)
        .sensoryFeedback(.impact(weight: .light), trigger: settled) { _, now in now != 0 }
        .sensoryFeedback(.success, trigger: fired)
        .accessibilityActions {
            if let leading { Button(leading.title) { fire(leading) } }
            ForEach(Array(trailing.enumerated()), id: \.offset) { _, action in
                Button(action.title) { fire(action) }
            }
        }
    }

    private func Reveal(_ action: SwipeAction, width: CGFloat, pill: CGFloat, isCommit: Bool)
        -> some View
    {
        Button {
            fire(action)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: action.systemImage)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.bounce, value: committed)
                    .frame(
                        width: committed && isCommit ? max(pill, width - gap * 2) : pill,
                        height: pillHeight
                    )
                    .background {
                        if action.destructive {
                            Capsule().fill(.red)
                        } else {
                            Capsule().fill(.brand)
                        }
                    }
                    .keyframeAnimator(initialValue: 1.0, trigger: committed) { view, scale in
                        view.scaleEffect(scale)
                    } keyframes: { _ in
                        CubicKeyframe(1.12, duration: 0.12)
                        CubicKeyframe(1.0, duration: 0.2)
                    }

                Text(action.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    .opacity(committed ? 0 : 1)
            }
            .frame(width: width)
            .clipped()
        }
        .buttonStyle(.plain)
        .allowsHitTesting(open == id)
    }

    private func dragged(_ translation: CGFloat) {
        if open != id { open = id }

        let low: CGFloat = trailing.isEmpty ? 0 : -rowWidth
        let high: CGFloat = leading == nil ? 0 : rowWidth
        offset = min(max(settled + translation, low), high)

        let past = abs(offset) > commitAt(offset < 0 ? trailing.count : 1)

        if past != committed {
            withAnimation(.easeInOut(duration: 0.25)) { committed = past }
        }
    }

    private func released(_ translation: CGFloat, velocity: CGFloat) {
        let projected = settled + translation + velocity * 0.15
        let target: CGFloat

        let trailingReveal = reveal(trailing.count)

        if projected > commitAt(1), let leading {
            commit(leading, to: rowWidth)

            return
        }

        if projected < -commitAt(trailing.count), let last = trailing.last {
            commit(last, to: -rowWidth)

            return
        }

        if projected > reveal(1) / 2, leading != nil {
            target = reveal(1)
        } else if projected < -trailingReveal / 2, !trailing.isEmpty {
            target = -trailingReveal
        } else {
            target = 0
        }

        withAnimation(.snappy) { offset = target }
        settled = target
        open = target == 0 ? nil : id
    }

    private func commit(_ action: SwipeAction, to edge: CGFloat) {
        withAnimation(.snappy) {
            offset = edge
        } completion: {
            fire(action)
        }
    }

    private func fire(_ action: SwipeAction) {
        fired += 1
        action.handler()
        open = nil
        close()
    }

    private func close() {
        settled = 0

        withAnimation(.snappy) {
            offset = 0
            committed = false
        }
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
                Group {
                    if hasFetched && numberingHides {
                        NoMatches
                    } else {
                        EmptyState
                    }
                }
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
                    if let tone = bannerTone {
                        Divider()
                        NextBanner(tone)
                            .padding(.vertical, dimensions.spacing.space12)
                    }

                    if listing.above > 0 {
                        RevealAbove(listing.above)
                    }

                    ForEach(listing.displayed) { chapter in
                        Divider()
                        Row(chapter)
                            .modifier(
                                SwipeActions(
                                    id: chapter.id,
                                    open: $swipeOpen,
                                    leading: swipeLeading(chapter),
                                    trailingActions: { swipeTrailing(chapter) }
                                )
                            )
                            .contextMenu { RowMenu(chapter, in: listing.sorted) }
                    }

                    if listing.hasMore {
                        ExpandToggle(listing)
                    }
                }
                .onScrollPhaseChange { _, phase in
                    if phase != .idle { swipeOpen = nil }
                }
                .transition(.opacity)
            }
        }
    }

    private var bannerTone: Palette.Tone? {
        switch cadence {
        case .none: nil
        case .predicted: .brand
        case .overdue, .hiatus: .warning
        case .finished, .sparse, .irregular, .dormant: .neutral
        }
    }

    private var settled: DetailsComposer.Cadence.State? {
        isForcing ? nil : cadence
    }

    private func NextBanner(_ tone: Palette.Tone) -> some View {
        let display = cadence.display
        let title =
            display.value.map { Text("\(Text(display.label)) \(Text($0))") } ?? Text(display.label)
        let message = cadence.detail.map { Text($0) }

        return ZStack {
            if isForcing {
                Estimating(title: title, message: message, glyph: display.glyph)
                    .transition(.opacity)
            } else {
                Banner(
                    title: title,
                    message: message,
                    systemImage: display.glyph,
                    tone: tone,
                    accessory: forceGlyph.map { glyph in
                        AnyView(
                            Image(systemName: glyph)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.brand)
                                .contentTransition(.symbolEffect(.replace))
                        )
                    },
                    action: forceGlyph == nil ? nil : onForce
                )
                .accessibilityHint(forceGlyph == nil ? "" : "Estimates the next chapter anyway")
                .transition(.opacity)
            }
        }
        .animation(.settle, value: settled)
    }

    private func Estimating(title: Text, message: Text?, glyph: String) -> some View {
        Banner(
            title: title,
            message: message,
            systemImage: glyph,
            tone: .neutral,
            accessory: AnyView(
                Image(systemName: "progress.indicator")
                    .font(.subheadline.weight(.semibold))
                    .symbolEffect(.rotate, options: .repeat(.continuous))
                    .unredacted()
            )
        )
        .redacted(reason: .placeholder)
        .shimmer()
        .accessibilityLabel("Estimating the next chapter")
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
    }

    private func Bar(_ width: CGFloat?) -> some View {
        Capsule()
            .fill(.primary.opacity(Layout.fillOpacity))
            .frame(maxWidth: width ?? .infinity, alignment: .leading)
            .frame(height: Layout.skeletonBarHeight)
    }

    private var EmptyState: some View {
        UnavailableView(
            hasFetched ? "No Chapters" : "No Chapters Yet",
            systemImage: hasFetched ? "book.closed" : "arrow.clockwise"
        ) {
            hasFetched
                ? Text("No source has chapters for this series.")
                : Text("This series hasn't been checked for chapters yet. Pull down to refresh.")
        }
        .frame(height: Layout.emptyStateHeight)
    }

    private var AllRead: some View {
        UnavailableView("All Caught Up", systemImage: "checkmark.circle") {
            Text("Every chapter here is marked as read.")
        } actions: {
            Button("Show Read Chapters") {
                withAnimation(.settle) { filter.clear() }
            }
            .buttonStyle(.glassProminent)
        }
        .frame(height: Layout.emptyStateHeight)
    }

    private var NoMatches: some View {
        UnavailableView("No Matching Chapters", systemImage: "line.3.horizontal.decrease") {
            Text(
                chapters.isEmpty
                    ? "\(numbering.label) hides every chapter of this series."
                    : "This series has chapters, but none of them match the filters you've set."
            )
        } actions: {
            Button("Clear Filters") {
                withAnimation(.settle) { filter.clear() }
                if chapters.isEmpty { onNumbering(.all) }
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
        .modifier(ListToggle())
        .padding(.top, dimensions.spacing.space8)
        .tappable {
            withAnimation {
                isExpanded.toggle()
                showingAbove = false
            }
        }
    }

    private func RevealAbove(_ count: Int) -> some View {
        let direction = sort.ascending ? "Earlier" : "Newer"

        return HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: "chevron.up")
            Text("Show \(count) \(direction) \(count == 1 ? "Chapter" : "Chapters")")
        }
        .modifier(ListToggle())
        .padding(.bottom, dimensions.spacing.space8)
        .tappable {
            withAnimation { showingAbove = true }
        }
    }

    private func Row(_ chapter: Chapter) -> some View {
        HStack(alignment: .center, spacing: dimensions.spacing.space12) {
            Icon(chapter)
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

    private func swipeLeading(_ chapter: Chapter) -> SwipeAction {
        SwipeAction(
            title: chapter.finished ? "Mark as Unread" : "Mark as Read",
            systemImage: chapter.finished ? "book" : "book.closed"
        ) {
            onMark(!chapter.finished, [chapter.number])
        }
    }

    private func swipeTrailing(_ chapter: Chapter) -> [SwipeAction] {
        switch state(for: chapter, downloads?.index[ChapterRecord.ID(rawValue: chapter.id)]) {
        case .completed:
            return [
                SwipeAction(title: "Delete Download", systemImage: "trash", destructive: true) {
                    onDelete(chapter.id)
                }
            ]

        case .queued, .downloading:
            return [
                SwipeAction(title: "Stop Download", systemImage: "stop.fill") {
                    onCancelDownload(chapter.id)
                }
            ]

        case .failed:
            return [
                SwipeAction(title: "Cancel", systemImage: "xmark", destructive: true) {
                    onCancelDownload(chapter.id)
                },
                SwipeAction(title: "Retry", systemImage: "arrow.clockwise") {
                    onDownload(chapter.id)
                },
            ]

        case .idle:
            guard chapter.canRead else { return [] }

            return [
                SwipeAction(title: "Download", systemImage: "arrow.down.circle.dotted") {
                    onDownload(chapter.id)
                }
            ]
        }
    }

    @ViewBuilder
    private func RowMenu(_ chapter: Chapter, in sorted: [Chapter]) -> some View {
        #if DEBUG
            Link(destination: DemoMode.shown(chapter.url, slug: chapter.sourceSlug)) {
                Label("Open in Browser", systemImage: "safari")
            }
        #else
            Link(destination: chapter.url) {
                Label("Open in Browser", systemImage: "safari")
            }
        #endif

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
        DetailsComposer.Chapters.enqueueable(chapters)
    }

    private func enqueue(_ chapters: [Chapter]) {
        for chapter in enqueueable(chapters) { onDownload(chapter.id) }
    }

    private func remove(_ chapters: [Chapter]) {
        for chapter in chapters where chapter.downloaded { onDelete(chapter.id) }
    }

    private func slice(above chapter: Chapter, in sorted: [Chapter]) -> [Chapter] {
        DetailsComposer.Chapters.slice(above: chapter, in: sorted)
    }

    private func slice(below chapter: Chapter, in sorted: [Chapter]) -> [Chapter] {
        DetailsComposer.Chapters.slice(below: chapter, in: sorted)
    }

    private func numbers(above chapter: Chapter, in sorted: [Chapter]) -> [Double] {
        slice(above: chapter, in: sorted).map(\.number)
    }

    private func numbers(below chapter: Chapter, in sorted: [Chapter]) -> [Double] {
        slice(below: chapter, in: sorted).map(\.number)
    }

    @ViewBuilder
    private func Icon(_ chapter: Chapter) -> some View {
        if let icon = chapter.sourceIcon {
            SourceIcon(
                icon, size: Layout.sourceIconSize,
                cornerRadius: dimensions.radius.radius8)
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
        .accessibilityValue(chapter.finished ? Text("Read") : Text(verbatim: ""))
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

            if chapter.finished {
                Image(systemName: "checkmark")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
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
