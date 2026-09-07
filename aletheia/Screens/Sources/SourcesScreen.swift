//
//  SourcesScreen.swift
//  aletheia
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
    @State private var editingSettings: SourceRecord?
    @State private var settingsVM: SourceSettingsViewModel?

    private struct Route: Identifiable, Hashable {
        let slug: String
        var id: String { slug }
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: dimensions.spacing.space16) {
                    Searchbar(
                        searchText: $searchText,
                        placeholder: "Search sources",
                        handoff: .init(
                            tint: .brand,
                            label: { "Search every source for \"\($0)\"" },
                            onSelect: { text in globalSearch = GlobalSearch(text) }
                        )
                    )

                    if let vm, vm.sources.isEmpty {
                        Empty
                    } else if let vm {
                        let pinned = filtered(vm.pinned)
                        let active = filtered(vm.active)
                        let disabled = filtered(vm.disabled)
                        let disconnected = filtered(vm.disconnected)

                        if !pinned.isEmpty {
                            ExpandableSection(
                                title: "Pinned", isExpanded: isExpanded("pinned"),
                                toggle: { toggle("pinned") }
                            ) {
                                Rows(pinned, vm: vm)
                            }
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
                .padding(.bottom, dimensions.screenMargin)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .wallpaper()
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
                            Task { await vm.updateAll() }
                        }
                        .labelStyle(.iconOnly)
                        .disabled(vm.isUpdating)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Source Lists", systemImage: "list.bullet.rectangle") {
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
            .sensoryFeedback(.success, trigger: vm?.sources.count ?? 0)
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
                SearchScreen(query: search.text, embedded: true)
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: searchText)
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

    @ViewBuilder
    private var Empty: some View {
        let lists = vm?.listCount ?? 0

        ContentUnavailableView {
            Label(
                lists == 0 ? "No Source Lists" : "Nothing Installed Yet",
                systemImage: lists == 0 ? "list.bullet.rectangle" : "puzzlepiece.extension")
        } description: {
            Text(
                lists == 0
                    ? "Sources come from source lists. Add one to browse and install them."
                    : "^[\(lists) list](inflect: true) ready to browse. Pick the sources you want."
            )
        } actions: {
            Button(lists == 0 ? "Add a Source List" : "Browse Source Lists") { showingLists = true }
                .buttonStyle(.glassProminent)
                .tint(.brand)
        }
        .padding(.top, dimensions.spacing.space32)
    }

    @ViewBuilder
    private func Rows(_ records: [SourceRecord], vm: SourcesViewModel) -> some View {
        LazyVStack(spacing: dimensions.spacing.space8) {
            ForEach(records, id: \.slug) { record in
                SourceRow(
                    record: record, source: compositor.registry.source(slug: record.slug),
                    state: vm.state(for: record),
                    hasUpdate: vm.hasUpdate(record),
                    menu: { Actions(record, vm: vm) }
                ) {
                    route = Route(slug: record.slug)
                }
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
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            if collapsed.contains(key) {
                collapsed.remove(key)
            } else {
                collapsed.insert(key)
            }
        }
    }
}

private enum SourceRowLayout {
    static let adultTint: Double = 0.05
    static let adultBorder: Double = 0.15
    static let inactiveOpacity: Double = 0.5
}

private struct SourceRow<Trailing: View>: View {
    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor

    let record: SourceRecord
    let source: Source?
    let state: SourceState
    var hasUpdate: Bool = false
    @ViewBuilder var menu: () -> Trailing
    var onTap: () -> Void

    @State private var ping: PingResult?

    private typealias Layout = SourceRowLayout

    private var isAdult: Bool {
        source?.descriptor.adultOnly == true
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Icon
            Info
            Spacer()
            Ping
            Overflow
        }
        .padding(.horizontal, dimensions.spacing.space12)
        .padding(.vertical, dimensions.spacing.space12)
        .background(
            Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .background(
            isAdult ? Palette.danger.opacity(Layout.adultTint) : .clear,
            in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .overlay {
            if isAdult {
                RoundedRectangle(cornerRadius: dimensions.radius.radius16)
                    .strokeBorder(.danger.opacity(Layout.adultBorder), lineWidth: 1)
            }
        }
        .opacity(state == .available || state == .obsolete ? 1 : Layout.inactiveOpacity)
        .contentShape(.rect)
        .tappable(action: onTap)
        .task {
            guard let source, !record.disabled else { return }
            let result = await source.ping(using: compositor.network)
            withAnimation(.smooth) { ping = result }
        }
    }

    @ViewBuilder
    private var Icon: some View {
        SourceIcon(
            source?.descriptor.icon, size: dimensions.size.icon40,
            cornerRadius: dimensions.radius.radius8)
    }

    private var Info: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            HStack(spacing: dimensions.spacing.space4) {
                Text(source?.descriptor.name ?? record.name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .layoutPriority(1)
                    .padding(.trailing, dimensions.spacing.space4)

                if source?.descriptor.adultOnly == true {
                    AdultBadge()
                }

                if record.pinned {
                    Badge(systemImage: "pin.fill", tone: .neutral, size: .compact)
                        .fixedSize()
                        .accessibilityLabel("Pinned")
                }

                if hasUpdate {
                    Badge(systemImage: "arrow.up", tone: .brand, size: .compact)
                        .fixedSize()
                        .accessibilityLabel("Update available")
                }

                if state.isNotable {
                    Badge(text: state.title, tone: state.tone, size: .compact)
                        .fixedSize()
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: dimensions.spacing.space8) {
                Text(source?.descriptor.baseURL.host() ?? record.baseURL.host() ?? record.slug)
                    .foregroundStyle(.secondary)

                if !record.version.isEmpty {
                    Text(record.version)
                        .foregroundStyle(.tertiary)
                }

                if !record.hash.isEmpty {
                    Text(record.hash.prefix(7))
                        .monospaced()
                        .foregroundStyle(.tertiary)
                }
            }
            .font(.caption)
            .lineLimit(1)
        }
    }

    private var Overflow: some View {
        Menu(content: menu) {
            Image(systemName: "ellipsis")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(width: dimensions.size.icon24, height: dimensions.size.icon24)
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var Ping: some View {
        if !record.disabled, let ping {
            HStack(spacing: dimensions.spacing.space4) {
                if let latency = ping.latency {
                    Text("\(latency.milliseconds)ms")
                        .font(.caption2)
                        .foregroundStyle(color(for: ping.status))
                        .contentTransition(.numericText())
                }
                Circle()
                    .fill(color(for: ping.status))
                    .frame(width: dimensions.size.dot, height: dimensions.size.dot)
            }
            .transition(.opacity.combined(with: .scale))
        }
    }

    private func color(for status: PingStatus) -> Color {
        switch status {
        case .healthy: .success
        case .slow: .warning
        case .down: .danger
        }
    }
}
