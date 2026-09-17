//
//  PanelBookmarksScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 23/8/2026.
//

import Kingfisher
import SwiftUI

struct PanelBookmarksScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @AppStorage(Preferences.Key.gridColumns) private var gridColumns = Preferences.Default
        .gridColumns
    @State private var vm: PanelBookmarksViewModel?
    @State private var route: PanelBookmarkRecord.ID?
    @State private var query = ""
    @State private var sort = PanelSort.newest
    @State private var deleting: PanelBookmarkRecord?

    init(vm: PanelBookmarksViewModel? = nil) {
        _vm = State(initialValue: vm)
    }

    private enum Layout {
        static let skeletonCards = 9
        static let fillOpacity = 0.05
    }

    private enum PanelSort: CaseIterable {
        case newest
        case oldest
        case series

        var label: String {
            switch self {
            case .newest: "Newest"
            case .oldest: "Oldest"
            case .series: "Series"
            }
        }
    }

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: dimensions.spacing.space12),
            count: max(1, gridColumns)
        )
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

    var body: some View {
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
        .navigationTitle("Saved Panels")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Search Panels")
        .autocorrectionDisabled()
        .navigationDestination(item: $route) { id in
            if let vm, let bookmark = vm.bookmarks.first(where: { $0.id == id }) {
                PanelBookmarkDetailScreen(bookmark: bookmark, vm: vm)
            }
        }
        .task {
            let model = vm ?? PanelBookmarksViewModel(database: compositor.database, assets: compositor.assets)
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

    private func Content(_ vm: PanelBookmarksViewModel) -> some View {
        let visible = visible(vm.bookmarks)

        return VStack(spacing: 0) {
            Controls(visible: visible.count, total: vm.bookmarks.count)

            if visible.isEmpty {
                ContentUnavailableView {
                    Label("No Matching Panels", systemImage: "line.3.horizontal.decrease")
                } description: {
                    Text("No saved panel matches this search.")
                } actions: {
                    Button("Clear Search") { query = "" }
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: dimensions.spacing.space16) {
                        ForEach(visible, id: \.id) { bookmark in
                            Card(bookmark, vm: vm)
                        }
                    }
                    .padding(.horizontal, dimensions.screenMargin)
                    .padding(.vertical, dimensions.spacing.space16)
                }
            }
        }
    }

    private func Controls(visible: Int, total: Int) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Text(query.isEmpty ? "\(total) saved" : "\(visible) of \(total)")
                .font(.caption)
                .foregroundStyle(.muted)
                .contentTransition(.numericText())

            Spacer(minLength: 0)

            Menu {
                Picker("Sort", selection: $sort) {
                    ForEach(PanelSort.allCases, id: \.self) { option in
                        Text(option.label).tag(option)
                    }
                }
            } label: {
                HStack(spacing: dimensions.spacing.space4) {
                    Text(sort.label)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, dimensions.spacing.space12)
                .frame(height: dimensions.touchTarget)
                .background(.primary.opacity(Layout.fillOpacity), in: .capsule)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel("Panel sort")
            .accessibilityValue(sort.label)
        }
        .padding(.horizontal, dimensions.screenMargin)
        .padding(.top, dimensions.spacing.space8)
    }

    private func Card(_ bookmark: PanelBookmarkRecord, vm: PanelBookmarksViewModel) -> some View {
        Button {
            route = bookmark.id
        } label: {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Cover(bookmark, vm: vm)

                Text(bookmark.seriesTitle)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(bookmark.chapterTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if let note = bookmark.note, !note.isEmpty {
                    Text(note)
                        .font(.caption2)
                        .foregroundStyle(.muted)
                        .lineLimit(2)
                }
            }
        }
        .buttonStyle(.pressable)
        .contextMenu {
            Button("Delete", systemImage: "trash", role: .destructive) {
                deleting = bookmark
            }
        }
        .accessibilityLabel(cardLabel(bookmark))
        .accessibilityHint("Opens saved panel")
    }

    @ViewBuilder
    private func Cover(_ bookmark: PanelBookmarkRecord, vm: PanelBookmarksViewModel) -> some View {
        let shape = RoundedRectangle(cornerRadius: dimensions.radius.radius12)

        Group {
            if let cover = vm.cover(for: bookmark) {
                KFImage(cover)
                    .resizable()
                    .placeholder { shape.fill(.primary.opacity(0.1)) }
                    .fade(duration: 0.25)
                    .scaledToFill()
            } else {
                shape.fill(.primary.opacity(0.1))
                    .overlay {
                        Image(systemName: "photo.badge.exclamationmark")
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .aspectRatio(11 / 16, contentMode: .fit)
        .clipShape(shape)
        .clipped()
    }

    private var Empty: some View {
        ContentUnavailableView(
            "No Saved Panels Yet",
            systemImage: "bookmark",
            description: Text(
                "Long-press a page in the reader to save it here."
            )
        )
    }

    private func Unavailable(_ failure: Failure, vm: PanelBookmarksViewModel) -> some View {
        ContentUnavailableView {
            Label(failure.title, systemImage: "exclamationmark.triangle")
        } description: {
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
            LazyVGrid(columns: columns, spacing: dimensions.spacing.space16) {
                ForEach(0..<Layout.skeletonCards, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                        RoundedRectangle(cornerRadius: dimensions.radius.radius12)
                            .fill(.primary.opacity(Layout.fillOpacity))
                            .aspectRatio(11 / 16, contentMode: .fit)

                        RoundedRectangle(cornerRadius: dimensions.radius.radius4)
                            .fill(.primary.opacity(Layout.fillOpacity))
                            .frame(height: 14)

                        RoundedRectangle(cornerRadius: dimensions.radius.radius4)
                            .fill(.primary.opacity(Layout.fillOpacity))
                            .frame(width: 72, height: 10)
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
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
