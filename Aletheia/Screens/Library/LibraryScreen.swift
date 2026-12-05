//
//  LibraryScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI
import Tagged

struct LibraryScreen: View {
    @Environment(\.database) private var database
    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor
    @Environment(\.router) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage(Preferences.Key.gridColumns) private var gridColumns = Preferences.Default
        .gridColumns
    @State private var vm: LibraryViewModel?

    @Namespace private var zoom
    @Namespace private var glass
    @State private var showingCollectionForm = false
    @State private var sortingSection: LibraryViewModel.Section?
    @State private var showingFilters = false
    @State private var grid = LibraryCollection.Proxy()
    @State private var folded: Set<LibraryViewModel.SectionID> = []
    @State private var route: LibraryRoute?
    @State private var confirmingLibraryRefresh = false
    @State private var confirmingSectionRefresh: LibraryViewModel.Section?
    @State private var deletingSection: LibraryViewModel.Section?
    @State private var markingRead: LibraryViewModel.Section?
    @State private var randomSeries: SeriesRecord.ID?
    @State private var editingCollection: CollectionRecord.ID?
    @State private var settings: CollectionSettingsViewModel?
    @State private var globalSearch: GlobalSearch?
    @State private var barHeight: CGFloat = 0
    @State private var picking: Picking?
    @State private var confirming: Pending?
    @State private var finished = 0
    @State private var detailsOpens = 0

    private struct Picking: Identifiable {
        let mode: LibraryCollectionPicker.Mode
        let series: Set<SeriesRecord.ID>
        var id: LibraryCollectionPicker.Mode { mode }
    }

    private struct Pending {
        let action: LibrarySeriesAction
        let series: Set<SeriesRecord.ID>
    }

    private enum Layout {
        static let placeholderCards = 12
        static let placeholderSort = "Last Read"
        static let placeholderOpacity = 0.1
        static let placeholderChevron: CGFloat = 12
        static let placeholderTitleWidth: CGFloat = 160
        static let placeholderTitleHeight: CGFloat = 18
    }

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: dimensions.spacing.space12),
            count: max(1, gridColumns)
        )
    }

    var body: some View {
        let sections = vm?.sections ?? []

        NavigationStack {
            ZStack {
                switch phase {
                case .content:
                    if let vm {
                        LibraryCollection(
                            sections: sections,
                            columns: gridColumns,
                            blurred: vm.blurredSeriesIds,
                            folded: folded,
                            zoom: zoom,
                            proxy: grid,
                            handoff: vm.searchText.isEmpty
                                ? nil
                                : .init(text: vm.searchText) { globalSearch = GlobalSearch($0) },
                            bottomInset: barHeight,
                            selection: vm.selection,
                            activity: activity(for:),
                            selected: { id in vm.selection.map { $0.contains(id) } },
                            onOpen: {
                                detailsOpens += 1
                                route = $0
                            },
                            onSelect: { vm.select($0, $1) },
                            onAction: { perform($0, on: [$1]) },
                            onFold: { folded.formSymmetricDifference([$0.id]) },
                            onSort: { sortingSection = $0 },
                            onRefreshSection: { confirmingSectionRefresh = $0 },
                            onRandom: {
                                detailsOpens += 1
                                randomSeries = $0.entries.randomElement()?.id
                            },
                            onCollapseOthers: { section in
                                folded = Set(sections.map(\.id)).subtracting([section.id])
                            },
                            onMarkAllRead: { markingRead = $0 },
                            onEditSection: { section in
                                guard let id = section.collectionId else { return }
                                Task { await edit(id) }
                            },
                            onDeleteSection: { deletingSection = $0 },
                            onRefresh: { confirmingLibraryRefresh = true },
                            onUnlock: { section in
                                guard case .collection(let id) = section.id else { return }
                                Task { _ = await compositor.privacy.unlock(id) }
                            },
                            onClearFilters: { withAnimation(.smooth) { vm.clearFilters() } }
                        )
                        .ignoresSafeArea()
                        .transition(.opacity)
                    }
                default:
                    ScrollView {
                        VStack(spacing: dimensions.spacing.space16) {
                            if let vm, !vm.searchText.isEmpty {
                                SearchHandoff(
                                    text: vm.searchText,
                                    tint: .brand,
                                    label: { "Search every source for \"\($0)\"" },
                                    onSelect: { globalSearch = GlobalSearch($0) }
                                )
                                .padding(.horizontal, dimensions.screenMargin)
                            }
                            Content
                        }
                    }
                    .transition(.opacity)
                }
            }
            .animation(.settle, value: phase)
            .endsInterval(.libraryReady, when: phase != .pending)
            .sensoryFeedback(.selection, trigger: folded)
            .sensoryFeedback(.impact(weight: .medium), trigger: detailsOpens)
            .sensoryFeedback(.impact(weight: .light), trigger: sortingSection?.id) { _, new in
                new != nil
            }
            .sensoryFeedback(.impact(weight: .light), trigger: confirmingSectionRefresh?.id) {
                _, new in
                new != nil
            }
            .wallpaper()
            .searchable(
                text: Binding(get: { vm?.searchText ?? "" }, set: { vm?.searchText = $0 }),
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search your library"
            )
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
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
                Text(
                    "^[\(section.entries.count) series](inflect: true) in \(section.name) will be refreshed."
                )
            }
            .alert(
                vm?.actionFailure?.title ?? "",
                isPresented: Binding(
                    get: { vm?.actionFailure != nil },
                    set: { if !$0 { vm?.actionFailure = nil } }),
                presenting: vm?.actionFailure
            ) { _ in
                Button("OK", role: .cancel) {}
            } message: { failure in
                Text(failure.message)
            }
            .safeAreaBar(edge: .bottom) {
                Footer(sections)
                    .animation(.settle, value: vm?.selection == nil)
                    .padding(.horizontal, dimensions.screenMargin)
                    .padding(.bottom, dimensions.spacing.space16)
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        barHeight = $0
                    }
            }
            .navigationTitle("Library")
            .navigationSubtitle(subtitle)
            .sheet(item: $picking) { picking in
                if let vm {
                    LibraryCollectionPicker(
                        mode: picking.mode, selected: picking.series.count,
                        targets: vm.targets(for: picking.series)
                    ) { target in
                        Task {
                            switch picking.mode {
                            case .add: await vm.add(picking.series, to: target.id)
                            case .remove: await vm.remove(picking.series, from: target.id)
                            }
                            if vm.actionFailure == nil { finished += 1 }
                        }
                    }
                }
            }
            .alert(
                confirmTitle,
                isPresented: Binding(
                    get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
                presenting: confirming
            ) { pending in
                Button(
                    confirmLabel(pending.action),
                    role: pending.action.isDestructive ? .destructive : nil
                ) {
                    guard let vm else { return }
                    Task {
                        switch pending.action {
                        case .markRead: await vm.markRead(pending.series)
                        case .markUnread: await vm.markUnread(pending.series)
                        case .removeFromLibrary: await vm.removeFromLibrary(pending.series)
                        default: return
                        }
                        if vm.actionFailure == nil { finished += 1 }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { pending in
                confirmMessage(pending.action)
            }
            .sensoryFeedback(.success, trigger: finished)
            .navigationDestination(for: SeriesEntry.self) { DetailsScreen(entry: $0) }
            .navigationDestination(item: $route) { route in
                DetailsScreen(entry: .library(route.series))
                    .navigationTransition(.zoom(sourceID: route.zoomID, in: zoom))
            }
            .navigationDestination(item: $globalSearch) { search in
                SeriesSearchScreen(query: search.text)
            }
            .navigationDestination(item: $editingCollection) { id in
                if let settings, let collection = settings.collections.first(where: { $0.id == id })
                {
                    CollectionSettingsScreen(vm: settings, collection: collection)
                }
            }
            .onChange(of: editingCollection) { _, id in
                guard id == nil else { return }
                Task { await vm?.loadCollections() }
            }
            .navigationDestination(item: $randomSeries) { id in
                DetailsScreen(entry: .library(id))
            }
            .alert(
                "Mark All as Read?",
                isPresented: Binding(
                    get: { markingRead != nil }, set: { if !$0 { markingRead = nil } }),
                presenting: markingRead
            ) { section in
                Button("Mark as Read") { Task { await vm?.markAllRead(section) } }
                Button("Cancel", role: .cancel) {}
            } message: { section in
                let unread = section.entries.count { $0.unreadCount > 0 }
                Text(
                    "Every chapter of ^[\(unread) series](inflect: true) in \(section.name) will be marked read."
                )
            }
            .deleteCollectionAlert($deletingSection) { section in
                guard let id = section.collectionId else { return }
                Task { await vm?.deleteCollection(id) }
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
                        trackers: vm.trackers,
                        collections: vm.collectionOptions,
                        scanlators: vm.scanlators,
                        languages: vm.languages,
                        tally: vm.tally,
                        matching: vm.filtered.count,
                        total: vm.entries.count,
                        isSaving: vm.isSaving
                    ) { draft, rule in
                        Task {
                            if let frozen = await vm.createSmartCollection(draft, rule: rule) {
                                compositor.rules.replace(frozen)
                            }
                        }
                    }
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

    private var subtitle: Text {
        guard let vm, !vm.isLoading, !vm.entries.isEmpty else { return Text("") }
        if let selection = vm.selection { return Text("\(selection.count) Selected") }
        return Text("^[\(vm.filtered.count) series](inflect: true)")
    }

    private func subject(_ series: Set<SeriesRecord.ID>) -> String {
        if series.count == 1, let id = series.first,
            let entry = vm?.entries.first(where: { $0.id == id })
        {
            return entry.title
        }
        return "\(series.count) Series"
    }

    private var confirmTitle: String {
        guard let confirming else { return "" }
        let subject = subject(confirming.series)
        return switch confirming.action {
        case .markRead: "Mark \(subject) as Read?"
        case .markUnread: "Mark \(subject) as Unread?"
        case .removeFromLibrary: "Remove \(subject) from Library?"
        default: ""
        }
    }

    private func confirmLabel(_ action: LibrarySeriesAction) -> LocalizedStringKey {
        action == .removeFromLibrary ? "Remove" : LocalizedStringKey(action.title)
    }

    private func confirmMessage(_ action: LibrarySeriesAction) -> Text {
        switch action {
        case .markRead: Text("Every chapter will be marked read.")
        case .markUnread: Text("Every chapter will be marked unread.")
        default: Text("Removed series also leave their collections. Reading progress is kept.")
        }
    }

    private func perform(_ action: LibrarySeriesAction, on series: Set<SeriesRecord.ID>) {
        guard !series.isEmpty else { return }
        switch action {
        case .addToCollection: picking = Picking(mode: .add, series: series)
        case .removeFromCollection: picking = Picking(mode: .remove, series: series)
        case .markRead, .markUnread, .removeFromLibrary:
            confirming = Pending(action: action, series: series)
        case .refresh: compositor.refresh.start(series: series, named: subject(series))
        case .refreshDetails: compositor.metadata.start(series: series)
        }
    }

    private func edit(_ id: CollectionRecord.ID) async {
        let model =
            settings
            ?? CollectionSettingsViewModel(
                database: database, assets: compositor.assets, rules: compositor.rules,
                lists: compositor.lists)
        settings = model
        await model.load()
        editingCollection = id
    }
}

// MARK: - Chrome

extension LibraryScreen {
    private enum FooterSlot: Hashable {
        case leading, middle, trailing
    }

    fileprivate func Footer(_ sections: [LibraryViewModel.Section]) -> some View {
        let selection = vm?.selection
        let morph: GlassEffectTransition = reduceMotion ? .identity : .matchedGeometry
        let swap = AnyTransition.replace(reduceMotion: reduceMotion)

        return GlassEffectContainer(spacing: dimensions.spacing.space12) {
            ZStack {
                if let vm, phase == .content || selection != nil {
                    LibraryFooterButton(
                        systemImage: selection == nil ? "circle.dashed" : "xmark",
                        label: selection == nil ? "Edit" : "Done"
                    ) {
                        withAnimation(.settle) { vm.toggleSelecting() }
                    }
                    .glassEffectID(FooterSlot.leading, in: glass)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let vm, let selection {
                    LibrarySelectionBar(enabled: !selection.isEmpty) { perform($0, on: selection) }
                        .glassEffectID(FooterSlot.middle, in: glass)
                        .glassEffectTransition(morph)
                        .transition(swap)

                    LibraryFooterButton(
                        systemImage: vm.isAllSelected ? "checklist.unchecked" : "checklist.checked",
                        label: vm.isAllSelected ? "Deselect All" : "Select All",
                        action: vm.toggleSelectAll
                    )
                    .glassEffectID(FooterSlot.trailing, in: glass)
                    .glassEffectTransition(morph)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(swap)
                } else {
                    if let vm {
                        LibraryCategoryHopper(
                            sections: sections,
                            activeID: grid.activeSection,
                            onJump: { id in grid.jump(to: id) },
                            onTop: { grid.top() },
                            onCreate: { showingCollectionForm = true },
                            onReorder: { ids in
                                Task { await vm.reorderCollections(ids) }
                            },
                            onDelete: { section in
                                guard let id = section.collectionId else { return }
                                Task { await vm.deleteCollection(id) }
                            }
                        )
                        .glassEffectID(FooterSlot.middle, in: glass)
                        .glassEffectTransition(morph)
                        .transition(swap)
                    }

                    LibraryActions(
                        onFilter: { showingFilters = true },
                        filtered: vm?.filter.isActive ?? false
                    )
                    .glassEffectID(FooterSlot.trailing, in: glass)
                    .glassEffectTransition(morph)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(swap)
                }
            }
        }
    }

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
        } else if vm?.filtered.isEmpty == true {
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
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    fileprivate func Empty(_ vm: LibraryViewModel) -> some View {
        if vm.isFiltered {
            UnavailableView("No Matching Series", systemImage: "line.3.horizontal.decrease") {
                Text("Nothing in your library matches.")
            } actions: {
                Button("Clear Filters") {
                    withAnimation(.smooth) { vm.clearFilters() }
                }
            }
        } else {
            UnavailableView("No Series Yet", systemImage: "books.vertical") {
                Text("Series you add from a source appear here.")
            } actions: {
                Button("Browse Sources") { router.tab = .sources }
                    .buttonStyle(.glassProminent)
            }
        }
    }

    fileprivate func Failed(_ failure: Failure) -> some View {
        UnavailableView(failure.title, systemImage: "exclamationmark.triangle") {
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
        VStack(alignment: .leading, spacing: 0) {
            SkeletonHeader

            LazyVGrid(columns: columns, spacing: dimensions.spacing.space16) {
                ForEach(0..<Layout.placeholderCards, id: \.self) { _ in
                    LibraryCard()
                }
            }
        }
        .padding(.horizontal, dimensions.screenMargin)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    fileprivate var SkeletonHeader: some View {
        HStack(spacing: dimensions.spacing.space8) {
            SkeletonBar(width: Layout.placeholderChevron, height: Layout.placeholderChevron)
            SkeletonBar(width: Layout.placeholderTitleWidth, height: Layout.placeholderTitleHeight)

            Spacer()

            Text(verbatim: Layout.placeholderSort)
                .font(.subheadline)
                .hidden()
                .padding(.horizontal, dimensions.spacing.space12)
                .frame(height: LibrarySectionHeader.pillHeight)
                .background(.surface, in: .capsule)
            Color.clear
                .frame(
                    width: LibrarySectionHeader.pillHeight, height: LibrarySectionHeader.pillHeight
                )
                .background(.surface, in: .circle)
        }
        .padding(.top, dimensions.spacing.space12)
        .padding(.bottom, dimensions.spacing.space8)
    }

    fileprivate func SkeletonBar(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: dimensions.radius.radius4)
            .fill(.primary.opacity(Layout.placeholderOpacity))
            .frame(width: width, height: height)
    }
}

struct LibraryRoute: Hashable {
    let section: LibraryViewModel.SectionID
    let series: SeriesRecord.ID

    var zoomID: String { "\(section)-\(series)" }
}
