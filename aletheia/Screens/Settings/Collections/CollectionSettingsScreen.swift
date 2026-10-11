//
//  CollectionSettingsScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

import SwiftUI

struct CollectionSettingsScreen: View {
    let vm: CollectionSettingsViewModel
    let collection: CollectionRecord

    @Environment(\.dimensions) private var dimensions

    @State private var hideFromHome: Bool
    @State private var requiresFaceId: Bool
    @State private var skipChapterUpdates: Bool
    @State private var activity: Visibility
    @State private var insights: Visibility
    @State private var hideFromRecommendations: Bool
    @State private var ruleEnabled: Bool
    @State private var editing = false
    @State private var showingMembers = false
    @State private var showingFilters = false
    @State private var showingRebuild = false

    private enum Layout {
        static let glyphWidth: CGFloat = 28
        static let paused = 0.4
    }

    init(vm: CollectionSettingsViewModel, collection: CollectionRecord) {
        self.vm = vm
        self.collection = collection
        _hideFromHome = State(initialValue: collection.hideFromHome)
        _requiresFaceId = State(initialValue: collection.requiresFaceId)
        _skipChapterUpdates = State(initialValue: collection.skipChapterUpdates)
        _activity = State(initialValue: collection.activityVisibility)
        _insights = State(initialValue: collection.insightsVisibility)
        _hideFromRecommendations = State(initialValue: collection.hideFromRecommendations)
        _ruleEnabled = State(initialValue: collection.ruleEnabled)
    }

    private var live: CollectionRecord {
        var live = collection
        live.requiresFaceId = requiresFaceId
        return live
    }

    var body: some View {
        Form {
            Section {
                Identity
            } header: {
                Text("Details")
            } footer: {
                Text("Both appear on this collection's section header in Library.")
            }

            Section {
                Members
            } header: {
                Text("Contents")
            }

            Section {
                Toggle("Enable Smart Filters", isOn: $ruleEnabled)

                Filters

                Rebuild
            } header: {
                Text("Smart Filters")
            } footer: {
                if !ruleEnabled {
                    Text("Paused. Nothing new gets added.")
                } else if collection.rule == nil {
                    Text("Add filters to fill this collection automatically.")
                } else {
                    Text(
                        "Matching series get added automatically. Only a rebuild removes anything."
                    )
                }
            }

            Section {
                Toggle("Hide from Home", isOn: $hideFromHome)

                VisibilityPicker(
                    title: "Activity", selection: $activity, fallback: live.activityDefault)

                VisibilityPicker(
                    title: "Insights", selection: $insights, fallback: live.insightsDefault,
                    options: [.shown, .blurred])

                Toggle("Hide from Recommendations", isOn: $hideFromRecommendations)

                Toggle("Require Face ID", isOn: $requiresFaceId)
            } header: {
                Text("Privacy")
            } footer: {
                Text(
                    "Hide from Home keeps its series off Home entirely. Activity can blur them, or hide them and leave them out of every count. Insights blurs them in other series' stories. Hide from Recommendations keeps them out of personalised picks. Require Face ID locks it in Library, and unlocking lasts until you quit the app."
                )
            }

            Section {
                Toggle("Skip Chapter Updates", isOn: $skipChapterUpdates)
            } header: {
                Text("Updates")
            } footer: {
                Text(
                    "Left out when your whole library is checked for new chapters. Refreshing this collection still works."
                )
            }
        }
        .task {
            guard let id = collection.id else { return }
            await vm.loadMembers(for: id)
        }
        .navigationTitle(collection.name)
        .navigationDestination(isPresented: $showingMembers) {
            CollectionMembersScreen(vm: vm, collection: collection)
        }
        .navigationDestination(isPresented: $showingFilters) {
            CollectionRuleScreen(vm: vm, collection: collection)
        }
        .navigationDestination(isPresented: $showingRebuild) {
            CollectionRebuildScreen(vm: vm, collection: collection)
        }
        .onChange(of: hideFromHome) { _, value in
            guard let id = collection.id else { return }
            Task { await vm.setHideFromHome(value, for: id) }
        }
        .onChange(of: requiresFaceId) { _, value in
            guard let id = collection.id else { return }
            Task { await vm.setRequiresFaceId(value, for: id) }
        }
        .onChange(of: skipChapterUpdates) { _, value in
            guard let id = collection.id else { return }
            Task { await vm.setSkipChapterUpdates(value, for: id) }
        }
        .onChange(of: activity) { _, value in
            guard let id = collection.id else { return }
            Task { await vm.setActivityVisibility(value, for: id) }
        }
        .onChange(of: insights) { _, value in
            guard let id = collection.id else { return }
            Task { await vm.setInsightsVisibility(value, for: id) }
        }
        .onChange(of: hideFromRecommendations) { _, value in
            guard let id = collection.id else { return }
            Task { await vm.setHideFromRecommendations(value, for: id) }
        }
        .onChange(of: ruleEnabled) { _, value in
            guard let id = collection.id else { return }
            Task { await vm.setRuleEnabled(value, for: id) }
        }
        .sheet(isPresented: $editing) {
            CollectionForm(
                isSaving: vm.isSaving,
                editing: CollectionForm.Draft(
                    name: collection.name,
                    description: collection.description,
                    hideFromHome: collection.hideFromHome,
                    requiresFaceId: collection.requiresFaceId
                )
            ) { draft in
                guard let id = collection.id else { return }
                Task { await vm.update(id, name: draft.name, description: draft.description) }
            }
        }
    }

    private var Identity: some View {
        Button {
            editing = true
        } label: {
            HStack(spacing: dimensions.spacing.space12) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text(collection.name)
                        .foregroundStyle(.textPrimary)
                        .lineLimit(1)

                    if let description = collection.description {
                        Text(description)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    } else {
                        Text("No description")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer(minLength: dimensions.spacing.space8)

                Image(systemName: "pencil")
                    .font(.footnote)
                    .fontWeight(.semibold)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Edits the name and description")
    }

    private var canEditFilters: Bool {
        ruleEnabled
    }

    private var Rebuild: some View {
        Button {
            showingRebuild = true
        } label: {
            HStack(spacing: dimensions.spacing.space12) {
                Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                    .font(.body)
                    .frame(width: Layout.glyphWidth)

                Text("Rebuild Collection")

                Spacer(minLength: 0)
            }
            .foregroundStyle(.brandText)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(collection.rule == nil)
        .opacity(collection.rule == nil ? Layout.paused : 1)
    }

    private var Filters: some View {
        Button {
            showingFilters = true
        } label: {
            HStack(spacing: dimensions.spacing.space12) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: Layout.glyphWidth)

                Text("Edit Filters")
                    .foregroundStyle(.textPrimary)

                Spacer(minLength: dimensions.spacing.space8)

                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .fontWeight(.semibold)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!canEditFilters)
        .opacity(canEditFilters ? 1 : Layout.paused)
        .animation(.smooth, value: canEditFilters)
    }

    private var Members: some View {
        Button {
            showingMembers = true
        } label: {
            HStack(spacing: dimensions.spacing.space12) {
                Image(systemName: "books.vertical")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: Layout.glyphWidth)

                Text("Series")
                    .foregroundStyle(.textPrimary)

                Spacer(minLength: dimensions.spacing.space8)

                if !vm.isLoadingMembers {
                    Text("\(vm.members.count)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .fontWeight(.semibold)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
