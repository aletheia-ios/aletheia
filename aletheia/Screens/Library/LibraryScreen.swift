//
//  LibraryScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI
import Tagged

private enum ScrollAnchor {
    static let top = "library.top"
}

struct LibraryScreen: View {
    @Environment(\.database) private var database
    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor
    @Environment(\.router) private var router

    @AppStorage(Preferences.Key.gridColumns) private var gridColumns = Preferences.Default
        .gridColumns
    @State private var vm: LibraryViewModel?

    @Namespace private var zoom
    @State private var showingCollectionForm = false
    @State private var sortingSection: LibraryViewModel.Section?
    @State private var showingFilters = false
    @State private var activeSectionID: LibraryViewModel.SectionID?
    @State private var confirmingLibraryRefresh = false
    @State private var confirmingSectionRefresh: LibraryViewModel.Section?
    @State private var globalSearch: GlobalSearch?

    private enum Layout {
        static let placeholderCards = 12
    }

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: dimensions.spacing.space12),
            count: max(1, gridColumns)
        )
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: dimensions.spacing.space16) {
                        if let vm {
                            Searchbar(
                                searchText: Binding(
                                    get: { vm.searchText }, set: { vm.searchText = $0 }),
                                placeholder: "Search Your Library",
                                handoff: .init(
                                    tint: .brand,
                                    label: { "Search every source for \"\($0)\"" },
                                    onSelect: { text in globalSearch = GlobalSearch(text) }
                                )
                            )
                            .padding(.horizontal, dimensions.screenMargin)
                        }

                        Content
                    }
                    .id(ScrollAnchor.top)
                    .padding(.top, dimensions.spacing.space8)
                    .animation(.settle, value: phase)
                }
                .wallpaper()
                .refreshable {
                    confirmingLibraryRefresh = true
                }
                .alert("Refresh Library?", isPresented: $confirmingLibraryRefresh) {
                    Button("Refresh") { compositor.refresh.start() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("^[\(vm?.entries.count ?? 0) series](inflect: true) will be refreshed.")
                }
                .alert(
                    "Refresh \(confirmingSectionRefresh?.name ?? "")?",
                    isPresented: Binding(
                        get: { confirmingSectionRefresh != nil },
                        set: { if !$0 { confirmingSectionRefresh = nil } }
                    ),
                    presenting: confirmingSectionRefresh
                ) { section in
                    Button("Refresh") {
                        compositor.refresh.start(
                            series: Set(section.entries.map(\.id)), named: section.name)
                    }
                    Button("Cancel", role: .cancel) {}
                } message: { section in
                    Text("^[\(section.entries.count) series](inflect: true) in \(section.name) will be refreshed.")
                }
                .safeAreaBar(edge: .bottom) {
                    ZStack(alignment: .bottom) {
                        if let vm {
                            LibraryCategoryHopper(
                                sections: vm.sections,
                                activeID: activeSectionID,
                                onJump: { id in
                                    withAnimation(.smooth) { proxy.scrollTo(id, anchor: .top) }
                                },
                                onTop: {
                                    withAnimation(.smooth) {
                                        proxy.scrollTo(ScrollAnchor.top, anchor: .top)
                                    }
                                },
                                onCreate: { showingCollectionForm = true },
                                onReorder: { ids in
                                    Task { await vm.reorderCollections(ids) }
                                },
                                onDelete: { section in
                                    guard let id = section.collectionId else { return }
                                    Task { await vm.deleteCollection(id) }
                                }
                            )
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        LibraryActions(
                            onFilter: { showingFilters = true },
                            filtered: vm?.filter.isActive ?? false
                        )
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .padding(.horizontal, dimensions.screenMargin)
                    .padding(.bottom, dimensions.spacing.space16)
                }
                .navigationTitle("Library")
                .navigationSubtitle(subtitle)
            .toolbarTitleDisplayMode(.large)
            .navigationDestination(for: SeriesEntry.self) { DetailsScreen(entry: $0) }
            .navigationDestination(for: LibraryRoute.self) { route in
                DetailsScreen(entry: .library(route.series))
                    .navigationTransition(.zoom(sourceID: route.zoomID, in: zoom))
            }
            .navigationDestination(item: $globalSearch) { search in
                SearchScreen(query: search.text, embedded: true)
            }
            .sheet(item: $sortingSection) { section in
                if let vm {
                    LibrarySortSheet(section: section) { sort, ascending in
                        Task { await vm.setSort(sort, ascending: ascending, for: section) }
                    }
                }
            }
            .sheet(isPresented: $showingFilters) {
                if let vm {
                    LibraryFilterSheet(
                        filter: Binding(get: { vm.filter }, set: { vm.filter = $0 }),
                        tags: vm.tags,
                        authors: vm.authors,
                        sources: vm.sources,
                        trackers: vm.trackers
                    )
                }
            }
            .sheet(isPresented: $showingCollectionForm) {
                if let vm {
                    CollectionForm(isSaving: vm.isSaving) { draft in
                        Task { await vm.createCollection(draft) }
                    }
                }
            }
            .task {
                let vm =
                    vm
                    ?? LibraryViewModel(
                        database: database,
                        assets: compositor.assets,
                        registry: compositor.registry,
                        privacy: compositor.privacy
                    )
                self.vm = vm
                await vm.load()
            }
            .task(id: vm?.searchText) {
                await vm?.search()
            }
            }
        }
    }

    private var subtitle: Text {
        guard let vm, !vm.isLoading, !vm.entries.isEmpty else { return Text("") }
        return Text("^[\(vm.filtered.count) series](inflect: true)")
    }
}

// MARK: - Chrome

extension LibraryScreen {
    fileprivate func activity(for id: SeriesRecord.ID) -> LibraryCard.Activity? {
        let refresh = compositor.refresh
        let checking = refresh.isChecking(series: id.rawValue)
        let queued = refresh.isQueued(series: id.rawValue)

        if checking { return .checking }
        return queued ? .queued : nil
    }
}

// MARK: - Content

extension LibraryScreen {
    fileprivate var phase: LoadPhase {
        if vm?.failure != nil {
            .failed
        } else if vm == nil || vm?.isLoading == true {
            .pending
        } else if vm?.sections.isEmpty == true {
            .empty
        } else {
            .content
        }
    }

    @ViewBuilder
    fileprivate var Content: some View {
        switch phase {
        case .failed:
            if let vm, let failure = vm.failure {
                Failed(failure)
                    .transition(.opacity)
            }
        case .pending:
            Skeleton
                .transition(.opacity)
        case .empty:
            if let vm {
                Empty(vm)
                    .transition(.opacity)
            }
        case .content:
            if let vm {
                Grid(vm)
                    .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    fileprivate func Empty(_ vm: LibraryViewModel) -> some View {
        if vm.isFiltered {
            ContentUnavailableView {
                Label("No Matching Series", systemImage: "line.3.horizontal.decrease")
            } description: {
                Text("Nothing in your library matches.")
            } actions: {
                Button("Clear Filters") {
                    withAnimation(.smooth) {
                        vm.searchText = ""
                        vm.filter.clear()
                    }
                }
            }
        } else {
            ContentUnavailableView {
                Label("No Series Yet", systemImage: "books.vertical")
            } description: {
                Text("Series you add from a source appear here.")
            } actions: {
                Button("Browse Sources") { router.tab = .sources }
                    .buttonStyle(.glassProminent)
            }
        }
    }


    @ViewBuilder
    fileprivate func Grid(_ vm: LibraryViewModel) -> some View {
        let sections = vm.sections

        if !sections.isEmpty {
            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                        SectionHeader(section)

                        if section.isLocked {
                            LockedSection(section)
                                .transition(.opacity)
                        } else if section.entries.isEmpty {
                            EmptySection
                                .transition(.opacity)
                        } else {
                            LazyVGrid(columns: columns, spacing: dimensions.spacing.space16) {
                                ForEach(section.entries) { entry in
                                    let route = LibraryRoute(
                                        section: section.id, series: entry.id)

                                    NavigationLink(value: route) {
                                        LibraryCard(
                                            title: entry.title,
                                            cover: entry.cover,
                                            unreadCount: entry.unreadCount,
                                            activity: activity(for: entry.id),
                                            obscured: vm.blurredSeriesIds.contains(entry.id),
                                            zoom: ZoomSource(
                                                id: route.zoomID, namespace: zoom)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                                }
                            }
                            .transition(.opacity)
                        }
                    }
                    .animation(.smooth(duration: 0.35), value: section.isLocked)
                    .id(section.id)
                    .onAppear { activeSectionID = section.id }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
        }
    }

    fileprivate func SortControl(_ section: LibraryViewModel.Section) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            Image(systemName: section.ascending ? "arrow.up" : "arrow.down")
                .font(.caption)
                .fontWeight(.semibold)
                .contentTransition(.symbolEffect(.replace))

            Text(section.sort.label)
                .font(.subheadline)
                .lineLimit(1)
                .contentTransition(.opacity)
        }
        .foregroundStyle(.secondary)
        .contentShape(.rect)
        .tappable { sortingSection = section }
        .animation(.settle, value: section.sort)
        .animation(.settle, value: section.ascending)
        .accessibilityLabel("Sort \(section.name)")
        .accessibilityValue("\(section.sort.label), \(section.sort.direction(ascending: section.ascending))")
    }

    fileprivate func SectionHeader(_ section: LibraryViewModel.Section) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            HStack(spacing: dimensions.spacing.space12) {
                if section.isLocked {
                    GlitchText(text: section.name)
                        .font(.headline)
                } else {
                    Text(section.name)
                        .font(.headline)
                }

                Text("\(section.entries.count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Spacer()

                if section.isLocked {
                    Image(systemName: "lock.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    SortControl(section)

                    if !section.entries.isEmpty {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .tappable { confirmingSectionRefresh = section }
                    }
                }
            }

            if let summary = section.summary, !section.isLocked {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.top, dimensions.spacing.space12)
        .padding(.bottom, dimensions.spacing.space4)
        .animation(.smooth(duration: 0.35), value: section.isLocked)
    }

    fileprivate func LockedSection(_ section: LibraryViewModel.Section) -> some View {
        ContentUnavailableView {
            Label("Locked", systemImage: "faceid")
        } description: {
            Text("^[\(section.total) series](inflect: true) behind Face ID.")
        } actions: {
            Button("Unlock") {
                guard case .collection(let id) = section.id else { return }
                Task { _ = await compositor.privacy.unlock(id) }
            }
            .buttonStyle(.glassProminent)
        }
    }

    fileprivate var EmptySection: some View {
        ContentUnavailableView {
            Label("Nothing Here", systemImage: "line.3.horizontal.decrease")
        } description: {
            Text("Series in this collection will show up here.")
        }
    }

    fileprivate func Failed(_ failure: Failure) -> some View {
        ContentUnavailableView {
            Label(failure.title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(failure.message)
        } actions: {
            if failure.isRetryable {
                Button("Try Again") {
                    Task { await vm?.load() }
                }
            }
        }
    }

    fileprivate var Skeleton: some View {
        LazyVGrid(columns: columns, spacing: dimensions.spacing.space16) {
            ForEach(0..<Layout.placeholderCards, id: \.self) { _ in
                LibraryCard()
            }
        }
        .padding(.horizontal, dimensions.screenMargin)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct LibraryRoute: Hashable {
    let section: LibraryViewModel.SectionID
    let series: SeriesRecord.ID

    var zoomID: String { "\(section)-\(series)" }
}
