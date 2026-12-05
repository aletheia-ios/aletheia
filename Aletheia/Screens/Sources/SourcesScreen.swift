//
//  SourcesScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI

struct SourcesScreen: View {
    @Environment(\.database) private var database
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var vm: SourcesViewModel?
    @State private var searchText = ""
    @State private var collapsed: Set<String> = ["disabled", "disconnected"]
    @State private var route: Route?
    @State private var globalSearch: GlobalSearch?
    @State private var showingLists = false
    @State private var pendingRemoval: SourceRecord?
    @State private var confirmingUpdate = false
    @State private var editingSettings: SourceRecord?
    @State private var settingsVM: SourceSettingsViewModel?
    @State private var pingToken = 0
    @State private var folds = 0
    @State private var toolbarPushes = 0

    private struct Route: Identifiable, Hashable {
        let slug: String
        var id: String { slug }
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: dimensions.spacing.space16) {
                    Searchbar(searchText: $searchText, placeholder: "Search sources")

                    if !searchText.isEmpty {
                        SearchHandoff(
                            text: searchText,
                            tint: .brand,
                            label: { "Search every source for \"\($0)\"" },
                            onSelect: { text in globalSearch = GlobalSearch(text) }
                        )
                    }

                    if let vm, vm.loaded, vm.sources.isEmpty {
                        Empty
                    } else if let vm {
                        let pinned = filtered(vm.pinned)
                        let active = filtered(vm.active)
                        let disabled = filtered(vm.disabled)
                        let disconnected = filtered(vm.disconnected)

                        if searchText.isEmpty {
                            Notices
                        }

                        if !pinned.isEmpty {
                            ExpandableSection(
                                title: "Pinned", isExpanded: isExpanded("pinned"),
                                toggle: { toggle("pinned") }
                            ) {
                                Rows(pinned, vm: vm)
                            }
                            .padding(.bottom, dimensions.spacing.space16)
                        }

                        Rows(active, vm: vm)

                        if !disabled.isEmpty {
                            ExpandableSection(
                                title: "Disabled", count: disabled.count,
                                isExpanded: isExpanded("disabled"), toggle: { toggle("disabled") }
                            ) {
                                Rows(disabled, vm: vm)
                            }
                        }

                        if !disconnected.isEmpty {
                            ExpandableSection(
                                title: "Disconnected", count: disconnected.count,
                                isExpanded: isExpanded("disconnected"),
                                toggle: { toggle("disconnected") }
                            ) {
                                Rows(disconnected, vm: vm)
                            }
                        }
                    }
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.vertical, dimensions.spacing.space8)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .wallpaper()
            .refreshable {
                pingToken += 1
                await vm?.refreshLists()
            }
            .navigationTitle("Sources")
            .toolbarTitleDisplayMode(.large)
            .toolbar {
                if let vm, !vm.updatable.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(
                            vm.updatable.count == 1
                                ? "Update 1 Source" : "Update \(vm.updatable.count) Sources",
                            systemImage: "arrow.down.circle"
                        ) {
                            confirmingUpdate = true
                        }
                        .labelStyle(.iconOnly)
                        .disabled(vm.isUpdating)
                    }

                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Source Lists", systemImage: "list.bullet.rectangle") {
                        toolbarPushes += 1
                        showingLists = true
                    }
                }
            }
            .alert(
                "Remove \(pendingRemoval?.name ?? "Source")?",
                isPresented: Binding(
                    get: { pendingRemoval != nil },
                    set: { if !$0 { pendingRemoval = nil } }),
                presenting: pendingRemoval
            ) { record in
                Button("Remove", role: .destructive) {
                    Task { await vm?.remove(record) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { record in
                Text(
                    "\(record.name) is deleted for good. Your series keep their chapters and reading progress, and show as disconnected until you reconnect them from Settings > Backup & Transfer."
                )
            }
            .alert(
                vm?.updatable.count == 1
                    ? "Update 1 Source?" : "Update \(vm?.updatable.count ?? 0) Sources?",
                isPresented: $confirmingUpdate
            ) {
                Button("Update") {
                    Task { await vm?.updateAll() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    (vm?.updatable ?? [])
                        .map { "\($0.entry.name) \($0.installedVersion) → \($0.entry.version)" }
                        .joined(separator: "\n")
                )
            }
            .alert(vm?.failure?.title ?? "", isPresented: failing, presenting: vm?.failure) { _ in
                Button("OK", role: .cancel) {}
            } message: { failure in
                Text(failure.sentence)
            }
            .sensoryFeedback(.success, trigger: vm?.sources.count ?? 0)
            .sensoryFeedback(.impact(weight: .light), trigger: folds)
            .sensoryFeedback(.impact(weight: .light), trigger: toolbarPushes)
            .sheet(
                isPresented: Binding(
                    get: { editingSettings != nil },
                    set: { if !$0 { editingSettings = nil } })
            ) {
                if let record = editingSettings, let settingsVM {
                    SourceSettingsSheet(vm: settingsVM, source: record)
                }
            }
            .navigationDestination(isPresented: $showingLists) {
                SourceListsScreen()
            }
            .navigationDestination(item: $route) { route in
                if let source = compositor.registry.source(slug: route.slug) {
                    SourceHomeScreen(
                        source: source, record: vm?.sources.first { $0.slug == route.slug })
                }
            }
            .navigationDestination(item: $globalSearch) { search in
                SeriesSearchScreen(query: search.text)
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: searchText)
            .animation(
                .spring(response: 0.35, dampingFraction: 0.8),
                value: [compositor.connection.usesVPN, compositor.connection.usesCellular]
            )
            .endsInterval(.sourcesReady, when: vm?.loaded == true)
            .task {
                let vm =
                    vm
                    ?? SourcesViewModel(
                        database: database, registry: compositor.registry,
                        installer: compositor.installer, lists: compositor.lists)
                self.vm = vm
                vm.start()
                await vm.refreshLists()
            }
        }
    }

    private var failing: Binding<Bool> {
        Binding(get: { vm?.failure != nil }, set: { if !$0 { vm?.failure = nil } })
    }

    @ViewBuilder
    private var Empty: some View {
        let lists = vm?.listCount ?? 0

        UnavailableView(
            lists == 0 ? "No Source Lists Yet" : "No Sources Yet",
            systemImage: lists == 0 ? "list.bullet.rectangle" : "puzzlepiece.extension"
        ) {
            if lists == 0 {
                Text("Sources come from source lists. Add one to browse and install them.")
            } else if lists == 1 {
                Text("1 source list ready to browse. Pick the sources you want.")
            } else {
                Text("\(lists) source lists ready to browse. Pick the sources you want.")
            }
        } actions: {
            Button(lists == 0 ? "Add a Source List" : "Browse Source Lists") { showingLists = true }
                .buttonStyle(.glassProminent)
                .tint(.brand)
        }
        .padding(.top, dimensions.spacing.space32)
    }

    @ViewBuilder
    private var Notices: some View {
        if compositor.connection.usesVPN {
            Banner(
                "VPN connected",
                message:
                    "Some sources block VPN traffic. If one stops loading, try turning the VPN off.",
                systemImage: "network.badge.shield.half.filled",
                tone: .warning
            )
            .transition(.move(edge: .top).combined(with: .opacity))
        }

        if compositor.connection.usesCellular {
            Banner(
                "Using mobile data",
                message: "Browsing and downloads use your data plan",
                systemImage: "antenna.radiowaves.left.and.right",
                tone: .neutral
            )
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private func Rows(_ records: [SourceRecord], vm: SourcesViewModel) -> some View {
        LazyVStack(spacing: dimensions.spacing.space8) {
            ForEach(records, id: \.slug) { record in
                SourceRow(
                    record: record, source: compositor.registry.source(slug: record.slug),
                    state: vm.state(for: record),
                    update: vm.update(for: record),
                    pingToken: pingToken,
                    menu: { Actions(record, vm: vm) }
                ) {
                    route = Route(slug: record.slug)
                }
                .accessibilityIdentifier("sources.row")
            }
        }
    }

    @ViewBuilder
    private func Actions(_ record: SourceRecord, vm: SourcesViewModel) -> some View {
        if record.installed {
            Button("About & Settings", systemImage: "gearshape") {
                if settingsVM == nil {
                    settingsVM = SourceSettingsViewModel(
                        database: compositor.database, registry: compositor.registry)
                }
                editingSettings = record
            }

            Divider()

            Button {
                vm.togglePinned(record)
            } label: {
                Label(
                    record.pinned ? "Unpin" : "Pin",
                    systemImage: record.pinned ? "pin.slash" : "pin")
            }

            Button {
                vm.toggleDisabled(record)
            } label: {
                Label(
                    record.disabled ? "Enable" : "Disable",
                    systemImage: record.disabled ? "checkmark.circle" : "pause.circle")
            }

            Divider()

            Button(role: .destructive) {
                pendingRemoval = record
            } label: {
                Label("Remove Source", systemImage: "trash")
            }
        } else {
            Button("Browse Source Lists", systemImage: "list.bullet.rectangle") {
                showingLists = true
            }
        }
    }

    private func filtered(_ list: [SourceRecord]) -> [SourceRecord] {
        guard !searchText.isEmpty else { return list }
        return list.filter { record in
            let name = compositor.registry.source(slug: record.slug)?.descriptor.name ?? record.slug
            return name.localizedCaseInsensitiveContains(searchText)
                || record.slug.localizedCaseInsensitiveContains(searchText)
        }
    }

    private func isExpanded(_ key: String) -> Bool {
        !collapsed.contains(key)
    }

    private func toggle(_ key: String) {
        folds += 1
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            if collapsed.contains(key) {
                collapsed.remove(key)
            } else {
                collapsed.insert(key)
            }
        }
    }
}
