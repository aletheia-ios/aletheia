//
//  SourceSettingsListScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

import SwiftUI

struct SourceSettingsListScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.router) private var router
    @State private var vm: SourceSettingsViewModel?
    @State private var searchText = ""
    @State private var editing: SourceRecord.ID?

    var body: some View {
        let failure = editing == nil ? vm?.failure : nil

        ScrollView {
            if let vm {
                if vm.sources.isEmpty, !vm.isLoading {
                    ContentUnavailableView {
                        Label("No Sources Yet", systemImage: "puzzlepiece")
                    } description: {
                        Text("Sources you install appear here.")
                    } actions: {
                        Button("Browse Sources") { router.tab = .sources }
                            .buttonStyle(.glassProminent)
                    }
                } else {
                    VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                        let pinned = filtered(vm.pinned, in: vm)
                        let active = filtered(vm.active, in: vm)
                        let disabled = filtered(vm.disabled, in: vm)

                        if pinned.isEmpty, active.isEmpty, disabled.isEmpty {
                            ContentUnavailableView.search(text: searchText)
                                .padding(.top, dimensions.spacing.space32)
                        } else {
                            Section("Pinned", pinned, in: vm)
                            Section("Active", active, in: vm)
                            Section("Disabled", disabled, in: vm)
                        }
                    }
                    .padding(.horizontal, dimensions.screenMargin)
                    .padding(.vertical, dimensions.spacing.space16)
                }
            }
        }
        .searchable(
            text: $searchText, placement: .navigationBarDrawer, prompt: "Search your sources")
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .navigationTitle("Manage Sources")
        .navigationSubtitle("Per-source privacy and controls")
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: searchText)
        .sheet(
            isPresented: Binding(
                get: { editing != nil }, set: { if !$0 { editing = nil } })
        ) {
            if let vm, let id = editing, let source = vm.sources.first(where: { $0.id == id }) {
                SourceSettingsSheet(vm: vm, source: source)
            }
        }
        .alert(
            failure?.title ?? "",
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { vm?.failure = nil } }),
            presenting: failure
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { failure in
            Text(failure.sentence)
        }
        .task {
            let model =
                vm
                ?? SourceSettingsViewModel(
                    database: compositor.database, registry: compositor.registry,
                    lists: compositor.lists, installer: compositor.installer)
            vm = model
            await model.load()
        }
    }

    @ViewBuilder
    private func Section(
        _ title: String,
        _ sources: [SourceRecord],
        in vm: SourceSettingsViewModel
    ) -> some View {
        if !sources.isEmpty {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                SectionHeader(title)

                ForEach(sources, id: \.id) { source in
                    SourceRow(
                        record: source,
                        source: vm.source(for: source),
                        state: vm.state(for: source),
                        update: vm.update(for: source),
                        badges: { Restrictions(source) },
                        onTap: { editing = source.id }
                    )
                }
            }
        }
    }

    private func filtered(_ sources: [SourceRecord], in vm: SourceSettingsViewModel)
        -> [SourceRecord]
    {
        guard !searchText.isEmpty else { return sources }
        return sources.filter { source in
            let name = vm.source(for: source)?.descriptor.name ?? source.name
            return name.localizedCaseInsensitiveContains(searchText)
                || source.slug.localizedCaseInsensitiveContains(searchText)
        }
    }

    @ViewBuilder
    private func Restrictions(_ source: SourceRecord) -> some View {
        if source.hideFromSearch == .hidden {
            Badge(systemImage: "eye.slash", tone: .neutral, size: .compact)
                .fixedSize()
                .accessibilityLabel("Hidden from search")
        }

        if source.requiresFaceId {
            Badge(systemImage: "faceid", tone: .neutral, size: .compact)
                .fixedSize()
                .accessibilityLabel("Face ID required")
        }
    }

}
