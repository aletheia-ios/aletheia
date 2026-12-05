//
//  CollectionSettingsListScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

import SwiftUI

struct CollectionSettingsListScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.database) private var database
    @Environment(\.dimensions) private var dimensions

    @State private var vm: CollectionSettingsViewModel?
    @State private var route: CollectionRecord.ID?
    @State private var editing = false
    @State private var creating = false
    @State private var showingFrozen = false
    @State private var pushes = 0
    @State private var deleting: CollectionRecord?

    var body: some View {
        Content
            .navigationTitle("Collections")
            .navigationSubtitle("Control and group your library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let vm, !vm.collections.isEmpty {
                        Button(editing ? "Done" : "Edit") {
                            withAnimation(.smooth) { editing.toggle() }
                        }
                    }
                }

                ToolbarSpacer(.fixed, placement: .topBarTrailing)

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        creating = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(editing)
                    .accessibilityLabel("New Collection")
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: pushes)
            .navigationDestination(item: $route) { id in
                if let vm, let collection = vm.collections.first(where: { $0.id == id }) {
                    CollectionSettingsScreen(vm: vm, collection: collection)
                }
            }
            .navigationDestination(isPresented: $showingFrozen) {
                CollectionFailuresScreen()
            }
            .sheet(isPresented: $creating) {
                if let vm {
                    CollectionForm(isSaving: vm.isSaving) { draft in
                        Task { await vm.create(draft) }
                    }
                }
            }
            .alert(
                "Delete \(deleting?.name ?? "")?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                presenting: deleting
            ) { collection in
                Button("Delete", role: .destructive) {
                    if let id = collection.id, let vm {
                        Task { await vm.delete(id) }
                    }
                    deleting = nil
                }
                Button("Cancel", role: .cancel) { deleting = nil }
            } message: { _ in
                Text("The series in it stay in your library.")
            }
            .task {
                let model =
                    vm
                    ?? CollectionSettingsViewModel(
                        database: database, assets: compositor.assets, rules: compositor.rules,
                        lists: compositor.lists)
                vm = model
                await model.load()
            }
    }

    @ViewBuilder
    private var Content: some View {
        if let vm {
            if vm.collections.isEmpty, !vm.isLoading {
                UnavailableView("No Collections Yet", systemImage: "rectangle.stack") {
                    Text("Group series in your library, and control what shows on Home.")
                } actions: {
                    Button("Create Collection") { creating = true }
                        .buttonStyle(.glassProminent)
                }
            } else {
                List {
                    #if DEBUG
                        let frozen =
                            DemoMode.holds("settings-collection-failures")
                                || DemoMode.holds("settings-collection-banner")
                            ? 1 : compositor.rules.count
                    #else
                        let frozen = compositor.rules.count
                    #endif
                    if frozen > 0 {
                        Section {
                            Banner(
                                "^[\(frozen) collection](inflect: true) stopped updating",
                                message: frozen == 1
                                    ? "Its filters point at something you no longer have"
                                    : "Their filters point at something you no longer have",
                                systemImage: "line.3.horizontal.decrease",
                                action: {
                                    pushes += 1
                                    showingFrozen = true
                                }
                            )
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                            .accessibilityHint("Opens the list of collections needing attention")
                        }
                    }

                    ForEach(vm.collections, id: \.id) { collection in
                        Row(collection)
                    }
                    .onMove { offsets, destination in
                        var ordered = vm.collections
                        ordered.move(fromOffsets: offsets, toOffset: destination)
                        Task { await vm.reorder(ordered.compactMap(\.id)) }
                    }
                    .onDelete { offsets in
                        guard let first = offsets.first else { return }
                        deleting = vm.collections[first]
                    }
                }
                .environment(\.editMode, .constant(editing ? .active : .inactive))
            }
        }
    }

    private func Row(_ collection: CollectionRecord) -> some View {
        Button {
            guard !editing else { return }
            pushes += 1
            route = collection.id
        } label: {
            HStack(spacing: dimensions.spacing.space12) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text(collection.name)
                        .foregroundStyle(.textPrimary)
                        .lineLimit(1)

                    Text(detail(for: collection))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: dimensions.spacing.space8)

                if !editing {
                    Image(systemName: "chevron.right")
                        .font(.footnote)
                        .fontWeight(.semibold)
                        .foregroundStyle(.tertiary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func detail(for collection: CollectionRecord) -> String {
        var parts: [String] = []
        if collection.rule != nil {
            if !collection.ruleEnabled {
                parts.append("Smart Filters paused")
            } else if let id = collection.id, compositor.rules.isFrozen(id) {
                parts.append("Smart Filters stopped updating")
            } else {
                parts.append("Smart Filters")
            }
        }
        if collection.hideFromHome { parts.append("Hidden from Home") }
        switch collection.activityVisibility {
        case .hidden: parts.append("Hidden from Activity")
        case .blurred: parts.append("Blurred in Activity")
        case .unset, .shown: break
        }
        if collection.insightsVisibility == .blurred { parts.append("Blurred in Insights") }
        if collection.hideFromRecommendations { parts.append("Hidden from Recommendations") }
        if collection.requiresFaceId { parts.append("Face ID required") }
        if collection.skipChapterUpdates { parts.append("Chapter updates skipped") }
        return parts.isEmpty ? "No restrictions" : parts.joined(separator: " · ")
    }
}
