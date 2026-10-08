//
//  SearchSettingsScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 19/9/2026.
//

import SwiftUI

struct SearchSettingsScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @State private var vm: SourceSettingsViewModel?
    @State private var hasRecents = !RecentSearches.entries.isEmpty
    @State private var managingSources = false

    var body: some View {
        Form {
            if let vm {
                Sources(vm)
            }

            Section {
                Button("Clear Recent Searches", role: .destructive) {
                    RecentSearches.clear()
                    hasRecents = false
                }
                .disabled(!hasRecents)
            } header: {
                Text("Recent Searches")
            }

            Section {
                NavigationLink("Manage Sources") { SourceSettingsListScreen() }
            } footer: {
                Text("Pin, lock, or remove sources, and change each source's own options.")
            }
        }
        .navigationTitle("Search Settings")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $managingSources) { SourceSettingsListScreen() }
        .task {
            let model =
                vm
                ?? SourceSettingsViewModel(
                    database: compositor.database, registry: compositor.registry)
            vm = model
            await model.load()
        }
    }

    @ViewBuilder
    private func Sources(_ vm: SourceSettingsViewModel) -> some View {
        let sources = vm.pinned + vm.active

        Section {
            if sources.isEmpty, !vm.isLoading {
                ContentUnavailableView {
                    Label("No Sources", systemImage: "puzzlepiece")
                } description: {
                    Text("Enabled sources appear here.")
                } actions: {
                    Button("Manage Sources") { managingSources = true }
                }
            } else {
                ForEach(sources, id: \.id) { source in
                    SourceToggle(source, in: vm)
                }
            }
        } header: {
            Text("Sources in Search")
        } footer: {
            Text("Adult sources stay out of search until you switch them on.")
        }
    }

    private func SourceToggle(_ record: SourceRecord, in vm: SourceSettingsViewModel)
        -> some View
    {
        let source = vm.source(for: record)

        return Toggle(
            isOn: Binding(
                get: { vm.isSearched(record) },
                set: { searched in Task { await vm.setSearched(searched, for: record) } }
            )
        ) {
            HStack(spacing: dimensions.spacing.space12) {
                SourceIcon(
                    source?.descriptor.icon, size: dimensions.size.icon32,
                    cornerRadius: dimensions.radius.radius8)

                Text(source?.descriptor.name ?? record.name)
                    .lineLimit(1)

                if vm.isAdultSource(record) {
                    AdultBadge()
                }
            }
        }
    }
}
