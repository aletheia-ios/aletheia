//
//  SourceHomeScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI

struct SourceHomeScreen: View {
    let source: Source
    let record: SourceRecord?

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor
    @State private var vm: SourceHomeViewModel?
    @State private var searchPreset: SourcePreset?
    @State private var seriesRoute: SeriesStub?
    @State private var showingSearch = false
    @State private var showingSettings = false
    @State private var settingsVM: SourceSettingsViewModel?


    private var presets: [SourcePreset] {
        source.presets.filter { !$0.hidden }.sorted { $0.order < $1.order }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                SourceHero(
                    source: source,
                    record: record,
                    entries: vm?.heroEntries ?? [],
                    isLoading: vm?.isLoadingHero ?? true
                )

                SourceSummary(source: source, record: record, vm: vm)
                    .padding(.horizontal, dimensions.screenMargin)

                if record != nil, let vm {
                    Actions(vm)
                        .padding(.horizontal, dimensions.screenMargin)
                }

                ForEach(presets) { preset in
                    SourcePresetRow(
                        source: source,
                        preset: preset,
                        onOpen: { searchPreset = preset },
                        onOpenSeries: { seriesRoute = $0 }
                    )
                    .padding(.horizontal, dimensions.screenMargin)
                }
            }
            .padding(.bottom, dimensions.spacing.space24)
        }
        .ignoresSafeArea(.container, edges: .top)
        .navigationTitle(source.descriptor.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $searchPreset) { preset in
            SearchScreen(source: source, preset: preset)
        }
        .navigationDestination(item: $seriesRoute) { stub in
            DetailsScreen(entry: .source(sourceSlug: source.descriptor.slug, stub: stub))
        }
        .navigationDestination(isPresented: $showingSearch) {
            SearchScreen(source: source)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingSearch = true
                } label: {
                    Image(systemName: "magnifyingglass")
                }
            }

            ToolbarSpacer(.fixed, placement: .topBarTrailing)

            if record != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if settingsVM == nil {
                            settingsVM = SourceSettingsViewModel(
                                database: compositor.database, registry: compositor.registry)
                        }
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
        }
        .sheet(isPresented: $showingSettings) {
            if let record, let settingsVM {
                SourceSettingsSheet(vm: settingsVM, source: record)
            }
        }
        .alert(
            vm?.failure?.title ?? "",
            isPresented: Binding(
                get: { vm?.failure != nil },
                set: { if !$0 { vm?.failure = nil } }),
            presenting: vm?.failure
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { failure in
            Text(failure.sentence)
        }
        .task {
            let vm =
                vm
                ?? SourceHomeViewModel(
                    source: source, requester: compositor.requester,
                    database: compositor.database, installer: compositor.installer,
                    lists: compositor.lists)
            self.vm = vm
            await vm.loadCredential()
            await vm.loadHero()
            await vm.loadPackage(listURL: record?.listURL)
        }
    }

    private func Actions(_ vm: SourceHomeViewModel) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            if let update = vm.update, update.blocked == nil {
                Button("Update to \(update.entry.version)") {
                    Task { await vm.applyUpdate() }
                }
                .buttonStyle(.glassProminent)
                .tint(.brand)
                .frame(maxWidth: .infinity)
            }

            if vm.canRevert {
                Button("Revert") { Task { await vm.revert() } }
                    .buttonStyle(.glass)
                    .frame(maxWidth: vm.update == nil ? .infinity : nil)
            }
        }
        .controlSize(.large)
        .disabled(vm.isWorking)
    }
}
