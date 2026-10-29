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
    @State private var hasRecents = !RecentSearches.titles.entries.isEmpty
    @State private var managingSources = false
    @State private var pushes = 0
    @AppStorage(Preferences.Key.searchAdultSources)
    private var adultSources = Preferences.Default.searchAdultSources

    private enum Layout {
        static let skeletonCount = 6
    }

    var body: some View {
        Form {
            Section {
                Picker("Adult-Only Sources", selection: $adultSources) {
                    ForEach(AdultSourceSearch.allCases) { Text($0.label).tag($0) }
                }
            } footer: {
                Text("Applies to global search. Sources hidden below stay hidden.")
            }

            if let vm, ready {
                Sources(vm)
            } else {
                Section {
                    ForEach(0..<Layout.skeletonCount, id: \.self) { _ in
                        SkeletonRow
                    }
                } header: {
                    Text("Sources in Search")
                }
            }

            Section {
                Button("Clear Recent Searches", role: .destructive) {
                    RecentSearches.titles.clear()
                    hasRecents = false
                }
                .disabled(!hasRecents)
            } header: {
                Text("Recent Searches")
            }

            Section {
                NavigationLink("Manage Sources") { SourceSettingsListScreen() }
                    .simultaneousGesture(TapGesture().onEnded { pushes += 1 })
            } footer: {
                Text("Pin, lock, or remove sources, and change each source's own options.")
            }
        }
        .scrollIndicators(.hidden)
        .animation(.settle, value: ready)
        .navigationTitle("Search Settings")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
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

    private var ready: Bool {
        guard let vm else { return false }
        return !(vm.isLoading && vm.pinned.isEmpty && vm.active.isEmpty)
    }

    @ViewBuilder
    private func Sources(_ vm: SourceSettingsViewModel) -> some View {
        let sources = vm.pinned + vm.active

        Section {
            if sources.isEmpty, !vm.isLoading {
                UnavailableView("No Sources", systemImage: "puzzlepiece") {
                    Text("Enabled sources appear here.")
                } actions: {
                    Button("Manage Sources") {
                        pushes += 1
                        managingSources = true
                    }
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

    private var SkeletonRow: some View {
        HStack(spacing: dimensions.spacing.space12) {
            RoundedRectangle(cornerRadius: dimensions.radius.radius8)
                .frame(width: dimensions.size.icon32, height: dimensions.size.icon32)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(verbatim: "Source name v1.0.0")
                Text(verbatim: "0000000000 · sources.example")
                    .font(.caption2.monospaced())
            }

            Spacer(minLength: 0)

            Toggle("", isOn: .constant(false))
                .labelsHidden()
        }
        .redacted(reason: .placeholder)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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

                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    HStack(spacing: dimensions.spacing.space8) {
                        Text(source?.descriptor.name ?? record.name)
                            .lineLimit(1)

                        HStack(spacing: dimensions.spacing.space4) {
                            if let version = source?.descriptor.displayedVersion, !version.isEmpty {
                                MiniBadge(text: Text(verbatim: "v\(version)"), fill: Palette.brand)
                            }

                            if vm.isAdultSource(record) {
                                AdultBadge()
                            }
                        }

                        if let languages = source?.descriptor.languages, !languages.isEmpty {
                            HStack(spacing: dimensions.spacing.space2) {
                                ForEach(languages, id: \.self) { language in
                                    Text(language.flag)
                                }
                            }
                            .font(.caption2)
                        }
                    }

                    if let identity = source?.descriptor.displayedIdentity(list: record.listURL),
                        !identity.isEmpty
                    {
                        Text(identity)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.muted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
        }
    }
}
