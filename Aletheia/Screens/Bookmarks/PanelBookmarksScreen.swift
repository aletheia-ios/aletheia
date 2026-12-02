//
//  PanelBookmarksScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 23/8/2026.
//

import Kingfisher
import SwiftUI
import Tagged

struct PanelBookmarksScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.displayScale) private var displayScale

    @Namespace private var zoom
    @State private var vm: PanelBookmarksViewModel?
    @State private var route: PanelBookmarkRecord.ID?
    @State private var query = ""
    @State private var sort = PanelSort.newest
    @State private var deleting: PanelBookmarkRecord?
    @State private var columnWidth: CGFloat = 0

    private let seriesId: SeriesRecord.ID?

    init(vm: PanelBookmarksViewModel? = nil, seriesId: SeriesRecord.ID? = nil) {
        _vm = State(initialValue: vm)
        self.seriesId = seriesId
    }

    private enum Layout {
        static let columns = 2
        static let fillOpacity = 0.1
        static let fallbackAspect: CGFloat = 11 / 16
        static let skeletonAspects: [[CGFloat]] = [[0.7, 1.4, 0.7], [1.4, 0.7, 0.7]]
    }

    private enum PanelSort: CaseIterable {
        case newest
        case oldest
        case series

        func label(scoped: Bool) -> String {
            switch self {
            case .newest: "Newest"
            case .oldest: "Oldest"
            case .series: scoped ? "Chapter" : "Series"
            }
        }
    }

    private var phase: LoadPhase {
        if let vm {
            if vm.failure != nil {
                .failed
            } else if vm.isLoading, vm.bookmarks.isEmpty {
                .pending
            } else if vm.bookmarks.isEmpty {
                .empty
            } else {
                .content
            }
        } else {
            .pending
        }
    }

    private var subtitle: String {
        guard seriesId != nil else { return "" }
        return vm?.bookmarks.first?.seriesTitle ?? ""
    }

    var body: some View {
        if seriesId == nil {
            Screen
                .searchable(
                    text: $query,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Search saved panels"
                )
                .autocorrectionDisabled()
        } else {
            Screen
        }
    }

    private var Screen: some View {
        ZStack {
            switch phase {
            case .content:
                if let vm { Content(vm).transition(.opacity) }
            case .empty:
                Empty.transition(.opacity)
            case .failed:
                if let vm, let failure = vm.failure {
                    Unavailable(failure, vm: vm).transition(.opacity)
                }
            default:
                Skeleton.transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .scrollIndicators(.hidden)
        .navigationTitle("Saved Panels")
        .navigationSubtitle(subtitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(PanelSort.allCases, id: \.self) { option in
                            Text(option.label(scoped: seriesId != nil)).tag(option)
                        }
                    }
                } label: {
                    Label(sort.label(scoped: seriesId != nil), systemImage: "arrow.up.arrow.down")
                }
                .accessibilityLabel("Sort panels")
                .accessibilityValue(sort.label(scoped: seriesId != nil))
            }
        }
        .endsInterval(.panelBookmarksOpen, when: phase != .pending)
        .navigationDestination(item: $route) { id in
            if let vm, let bookmark = vm.bookmarks.first(where: { $0.id == id }) {
                PanelBookmarkDetailScreen(bookmark: bookmark, vm: vm)
                    .navigationTransition(.zoom(sourceID: id.rawValue, in: zoom))
            }
        }
        .task {
            let model =
                vm
                ?? PanelBookmarksViewModel(
                    database: compositor.database, assets: compositor.assets, seriesId: seriesId)
            vm = model
            model.observe()
        }
        .alert(
            "Delete Panel?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { bookmark in
            Button("Delete", role: .destructive) { Task { await vm?.delete(bookmark) } }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: { _ in
            Text("This deletes the saved image and its note. It can't be undone.")
        }
    }

    @ViewBuilder
    private func Content(_ vm: PanelBookmarksViewModel) -> some View {
        let visible = visible(vm.bookmarks)

        if visible.isEmpty {
            UnavailableView("No Matching Panels", systemImage: "line.3.horizontal.decrease") {
                Text("No saved panel matches this search.")
            } actions: {
                Button("Clear Search") { query = "" }
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                    Header(visible)
                    Wall(visible, vm: vm)
                }
                .padding(.horizontal, dimensions.spacing.space8)
                .padding(.vertical, dimensions.spacing.space16)
            }
        }
    }

    private func Header(_ bookmarks: [PanelBookmarkRecord]) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
            Text("^[\(bookmarks.count) panel](inflect: true)")
                .font(.largeTitle)
                .fontWeight(.bold)

            Summary(bookmarks)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, dimensions.spacing.space8)
    }

    @ViewBuilder
    private func Summary(_ bookmarks: [PanelBookmarkRecord]) -> some View {
        if seriesId == nil {
            Text("From \(Set(bookmarks.map(\.seriesId)).count) series")
        } else {
            let chapters = Set(bookmarks.map(\.chapterNumber)).sorted()

            if let first = chapters.first, let last = chapters.last {
                if chapters.count == 1 {
                    Text("From Chapter \(ReadingFormat.number(first))")
                } else {
                    Text(
                        "From \(chapters.count) chapters, Ch. \(ReadingFormat.number(first)) to Ch. \(ReadingFormat.number(last))"
                    )
                }
            }
        }
    }

    private func Wall(_ bookmarks: [PanelBookmarkRecord], vm: PanelBookmarksViewModel) -> some View {
        let columns = PanelBookmarksViewModel.columns(bookmarks, count: Layout.columns) {
            vm.aspect(for: $0) ?? Layout.fallbackAspect
        }

        return HStack(alignment: .top, spacing: dimensions.spacing.space8) {
            ForEach(columns.indices, id: \.self) { index in
                LazyVStack(spacing: dimensions.spacing.space8) {
                    ForEach(columns[index], id: \.id) { bookmark in
                        Tile(bookmark, vm: vm)
                    }
                }
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width.rounded()
                } action: {
                    columnWidth = $0
                }
            }
        }
    }

    private func Tile(_ bookmark: PanelBookmarkRecord, vm: PanelBookmarksViewModel) -> some View {
        Button {
            route = bookmark.id
        } label: {
            Art(bookmark, vm: vm)
                .obscured(vm.isBlurred(bookmark))
                .clipShape(RoundedRectangle(cornerRadius: dimensions.radius.radius12))
                .overlay(alignment: .bottomLeading) { Tag(bookmark, blurred: vm.isBlurred(bookmark)) }
                .overlay(alignment: .topTrailing) {
                    if let note = bookmark.note, !note.isEmpty {
                        Image(systemName: "text.quote")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .padding(dimensions.spacing.space8)
                            .background(.regularMaterial, in: .circle)
                            .environment(\.colorScheme, .dark)
                            .padding(dimensions.spacing.space8)
                    }
                }
        }
        .buttonStyle(.pressable)
        .matchedTransitionSource(id: bookmark.id?.rawValue ?? 0, in: zoom)
        .contextMenu {
            Button("Delete", systemImage: "trash", role: .destructive) {
                deleting = bookmark
            }
        }
        .accessibilityLabel(
            vm.isBlurred(bookmark) ? Text("Blurred panel") : Text(cardLabel(bookmark)))
        .accessibilityHint("Opens saved panel")
        .accessibilityIdentifier("panels.tile")
    }

    private func Art(_ bookmark: PanelBookmarkRecord, vm: PanelBookmarksViewModel) -> some View {
        let shape = RoundedRectangle(cornerRadius: dimensions.radius.radius12)
        let aspect = vm.aspect(for: bookmark) ?? Layout.fallbackAspect
        let slot = CGSize(width: columnWidth, height: (columnWidth / aspect).rounded())

        return Color.clear
            .aspectRatio(aspect, contentMode: .fit)
            .overlay {
                if let cover = vm.cover(for: bookmark) {
                    if columnWidth > 0 {
                        KFImage(cover)
                            .setProcessor(CoverDownsampler(size: slot, mode: .fill))
                            .scaleFactor(displayScale)
                            .loadDiskFileSynchronously(false)
                            .backgroundDecode()
                            .resizable()
                            .placeholder { shape.fill(.primary.opacity(Layout.fillOpacity)) }
                            .fade(duration: 0.25)
                            .scaledToFill()
                    } else {
                        shape.fill(.primary.opacity(Layout.fillOpacity))
                    }
                } else {
                    shape.fill(.primary.opacity(Layout.fillOpacity))
                        .overlay {
                            Image(systemName: "photo.badge.exclamationmark")
                                .foregroundStyle(.secondary)
                        }
                }
            }
            .clipShape(shape)
    }

    private func Tag(_ bookmark: PanelBookmarkRecord, blurred: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if seriesId == nil {
                Text(blurred ? BrailleText.encode(bookmark.seriesTitle) : bookmark.seriesTitle)
                    .fontWeight(.semibold)
            }

            Text("Ch. \(ReadingFormat.number(bookmark.chapterNumber))")
                .fontWeight(seriesId == nil ? .regular : .semibold)
                .foregroundStyle(seriesId == nil ? HierarchicalShapeStyle.secondary : .primary)
        }
        .font(.caption2)
        .lineLimit(1)
        .padding(.horizontal, dimensions.spacing.space8)
        .padding(.vertical, dimensions.spacing.space4)
        .background(.regularMaterial, in: .rect(cornerRadius: dimensions.radius.radius8))
        .environment(\.colorScheme, .dark)
        .padding(dimensions.spacing.space8)
    }

    private var Empty: some View {
        UnavailableView("No Saved Panels Yet", systemImage: "bookmark") {
            Text("Long-press a page in the reader to save it here.")
        }
    }

    private func Unavailable(_ failure: Failure, vm: PanelBookmarksViewModel) -> some View {
        UnavailableView(failure.title, systemImage: "exclamationmark.triangle") {
            Text(failure.message)
        } actions: {
            if failure.isRetryable {
                Button("Try Again") { vm.retry() }
                    .buttonStyle(.glassProminent)
            }
        }
    }

    private var Skeleton: some View {
        ScrollView {
            HStack(alignment: .top, spacing: dimensions.spacing.space8) {
                ForEach(Layout.skeletonAspects.indices, id: \.self) { column in
                    VStack(spacing: dimensions.spacing.space8) {
                        ForEach(Layout.skeletonAspects[column].indices, id: \.self) { row in
                            RoundedRectangle(cornerRadius: dimensions.radius.radius12)
                                .fill(.primary.opacity(Layout.fillOpacity))
                                .aspectRatio(Layout.skeletonAspects[column][row], contentMode: .fit)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, dimensions.spacing.space8)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func visible(_ bookmarks: [PanelBookmarkRecord]) -> [PanelBookmarkRecord] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = needle.isEmpty
            ? bookmarks
            : bookmarks.filter {
                $0.seriesTitle.localizedCaseInsensitiveContains(needle)
                    || $0.chapterTitle.localizedCaseInsensitiveContains(needle)
                    || ($0.note?.localizedCaseInsensitiveContains(needle) ?? false)
            }

        switch sort {
        case .newest:
            return matching.sorted { $0.createdDate > $1.createdDate }
        case .oldest:
            return matching.sorted { $0.createdDate < $1.createdDate }
        case .series:
            return matching.sorted {
                let order = $0.seriesTitle.localizedStandardCompare($1.seriesTitle)
                if order != .orderedSame { return order == .orderedAscending }
                if $0.chapterNumber != $1.chapterNumber {
                    return $0.chapterNumber < $1.chapterNumber
                }
                return $0.createdDate > $1.createdDate
            }
        }
    }

    private func cardLabel(_ bookmark: PanelBookmarkRecord) -> String {
        [bookmark.seriesTitle, bookmark.chapterTitle, bookmark.note]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }
}
