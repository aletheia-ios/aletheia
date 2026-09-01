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
    @AppStorage(Preferences.Key.bypassAdultSources) private var bypassAdult = Preferences.Default
        .bypassAdultSources

    @State private var vm: SourceSettingsViewModel?
    @State private var editing: SourceRecord.ID?

    var body: some View {
        ScrollView {
            if let vm {
                if vm.sources.isEmpty, !vm.isLoading {
                    ContentUnavailableView(
                        "No Sources",
                        systemImage: "puzzlepiece",
                        description: Text("Sources you install appear here.")
                    )
                } else {
                    VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                        Section("Pinned", vm.pinned, in: vm)
                        Section("Active", vm.active, in: vm)
                        Section("Disabled", vm.disabled, in: vm)
                    }
                    .padding(.horizontal, dimensions.screenMargin)
                    .padding(.vertical, dimensions.spacing.space16)
                }
            }
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .navigationTitle("Manage Sources")
        .navigationSubtitle("Where your series are read from")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(
            isPresented: Binding(
                get: { editing != nil }, set: { if !$0 { editing = nil } })
        ) {
            if let vm, let id = editing, let source = vm.sources.first(where: { $0.id == id }) {
                SourceSettingsSheet(vm: vm, source: source)
            }
        }
        .task {
            let model =
                vm
                ?? SourceSettingsViewModel(database: compositor.database, registry: compositor.registry)
            model.bypassAdult = bypassAdult
            vm = model
            await model.load()
        }
        .task(id: bypassAdult) { vm?.bypassAdult = bypassAdult }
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
                    SettingsCard(
                        title: source.name,
                        systemImage: vm.icon(for: source) == nil ? "puzzlepiece.extension" : nil,
                        icon: vm.icon(for: source),
                        detail: detail(for: source),
                        adult: vm.isAdultSource(source)
                    ) { editing = source.id }
                }
            }
        }
    }

    private func detail(for source: SourceRecord) -> String {
        var parts: [String] = []
        switch source.hideFromSearch {
        case .hidden: parts.append("Hidden from search")
        case .shown: parts.append("Shown in search")
        case .unset: break
        }
        if source.requiresFaceId { parts.append("Face ID required") }
        return parts.isEmpty ? "No restrictions" : parts.joined(separator: " · ")
    }
}
