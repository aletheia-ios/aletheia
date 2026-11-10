//
//  SourceHomeScreen.swift
//  Aletheia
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
    @State private var detailsOpens = 0
    @State private var toolbarPushes = 0
    @State private var showingSearch = false
    @State private var confirmingRevert = false
    @State private var settingsVM: SourceSettingsViewModel?
    @State private var titleOnScreen = true

    static let safeArea = "SourceHomeSafeArea"

    private var presets: [SourcePreset] {
        source.presets.filter { !$0.hidden }.sorted { $0.order < $1.order }
    }

    private var isLocked: Bool {
        compositor.privacy.isLocked(record)
    }

    var body: some View {
        ZStack {
            if isLocked {
                Locked
                    .transition(.opacity)
            } else {
                Content
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.35), value: isLocked)
        .coordinateSpace(.named(Self.safeArea))
        .navigationTitle(source.descriptor.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $searchPreset) { preset in
            SearchScreen(source: source, preset: preset)
        }
        .navigationDestination(item: $seriesRoute) { stub in
            DetailsScreen(entry: .source(sourceSlug: source.descriptor.slug, stub: stub))
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: detailsOpens)
        .sensoryFeedback(.impact(weight: .light), trigger: toolbarPushes)
        .navigationDestination(isPresented: $showingSearch) {
            SearchScreen(source: source)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                let hidden = titleOnScreen && !isLocked
                Text(source.descriptor.name)
                    .font(.headline)
                    .lineLimit(1)
                    .opacity(hidden ? 0 : 1)
                    .accessibilityHidden(hidden)
                    .animation(.settle, value: hidden)
            }

            if !isLocked {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        toolbarPushes += 1
                        showingSearch = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                }
            }

            if !isLocked, record != nil {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)

                ToolbarItem(placement: .topBarTrailing) {
                    Menu("More", systemImage: "ellipsis") {
                        Button("About & Settings", systemImage: "info.circle") {
                            openSettings()
                        }

                        if let vm, let previous = vm.previousVersion {
                            Button("Revert to \(previous)", systemImage: "arrow.uturn.backward") {
                                confirmingRevert = true
                            }
                            .disabled(vm.isWorking)
                        }
                    }
                }
            }
        }
        .sheet(
            isPresented: Binding(
                get: { settingsVM != nil },
                set: { if !$0 { settingsVM = nil } })
        ) {
            if let record, let settingsVM {
                SourceSettingsSheet(vm: settingsVM, source: record)
            }
        }
        .alert(
            "Revert to \(vm?.previousVersion ?? "")?",
            isPresented: $confirmingRevert
        ) {
            Button("Revert") {
                Task { await vm?.revert() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "\(source.descriptor.name) goes back to the version you had before. You can update again any time."
            )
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
        .task(id: isLocked) {
            guard !isLocked else { return }
            let vm =
                vm
                ?? SourceHomeViewModel(
                    source: source, database: compositor.database,
                    installer: compositor.installer)
            self.vm = vm
            await vm.loadHero()
            await vm.loadPackage(listURL: record?.listURL)
        }
    }

    private func openSettings() {
        guard record != nil else { return }
        settingsVM = SourceSettingsViewModel(
            database: compositor.database, registry: compositor.registry)
    }

    private var Locked: some View {
        UnavailableView("Locked", systemImage: "faceid") {
            Text("Unlock to browse this source.")
        } actions: {
            Button("Unlock") {
                guard let id = record?.id else { return }
                Task { _ = await compositor.privacy.unlock(id) }
            }
            .buttonStyle(.glassProminent)
        }
    }

    private var Content: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                SourceHero(
                    source: source,
                    record: record,
                    entries: vm?.heroEntries ?? [],
                    isLoading: vm?.isLoadingHero ?? true,
                    onTitleVisibility: { titleOnScreen = $0 }
                )

                SourceSummary(source: source, vm: vm, onSettings: openSettings)
                    .padding(.horizontal, dimensions.screenMargin)

                ForEach(presets) { preset in
                    SourcePresetRow(
                        source: source,
                        preset: preset,
                        onOpen: { searchPreset = preset },
                        onOpenSeries: {
                            detailsOpens += 1
                            seriesRoute = $0
                        }
                    )
                    .padding(.horizontal, dimensions.screenMargin)
                }
            }
            .padding(.bottom, dimensions.spacing.space24)
        }
        .ignoresSafeArea(.container, edges: .top)
    }
}
