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
    @State private var editing = false
    @State private var showingMembers = false

    private enum Layout {
        static let glyphWidth: CGFloat = 28
    }

    init(vm: CollectionSettingsViewModel, collection: CollectionRecord) {
        self.vm = vm
        self.collection = collection
        _hideFromHome = State(initialValue: collection.hideFromHome)
        _requiresFaceId = State(initialValue: collection.requiresFaceId)
        _skipChapterUpdates = State(initialValue: collection.skipChapterUpdates)
    }

    var body: some View {
        Form {
            Section {
                Identity
            } footer: {
                Text("Both appear on this collection's section header in Library.")
            }

            Section {
                Members
            }

            Section {
                Toggle("Hide from Home", isOn: $hideFromHome)
            } footer: {
                Text("Series in this collection won't appear anywhere on Home.")
            }

            Section {
                Toggle("Skip Chapter Updates", isOn: $skipChapterUpdates)
            } footer: {
                Text(
                    "Leaves these out of the library-wide check for new chapters. Refreshing this collection on its own still checks them."
                )
            }

            Section {
                Toggle("Require Face ID", isOn: $requiresFaceId)
            } footer: {
                Text(
                    "Hidden in Library until you unlock it, for this app session only. A series it shares with another collection shows blurred until then."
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

    private var Members: some View {
        Button {
            showingMembers = true
        } label: {
            HStack(spacing: dimensions.spacing.space12) {
                Image(systemName: "books.vertical")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: Layout.glyphWidth)

                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text("Series")
                        .foregroundStyle(.textPrimary)

                    Text("See what's in here, and take things out")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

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
