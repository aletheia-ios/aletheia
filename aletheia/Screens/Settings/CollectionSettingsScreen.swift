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
    @State private var editing = false
    @State private var route: SeriesEntry?
    @State private var removing: CollectionSettingsViewModel.Member?

    private enum Layout {
        static let coverWidth: CGFloat = 58
        static let coverHeight: CGFloat = 70
        static let skeletonRows = 4
        static let skeletonTitleWidths: [CGFloat] = [140, 96, 172, 118]
        static let skeletonBarHeight: CGFloat = 12
    }

    init(vm: CollectionSettingsViewModel, collection: CollectionRecord) {
        self.vm = vm
        self.collection = collection
        _hideFromHome = State(initialValue: collection.hideFromHome)
        _requiresFaceId = State(initialValue: collection.requiresFaceId)
    }

    var body: some View {
        Form {
            Section {
                Identity
            } footer: {
                Text("Both appear on this collection's section header in Library.")
            }

            Section {
                Toggle("Hide from Home", isOn: $hideFromHome)
            } footer: {
                Text("Series in this collection won't appear anywhere on Home.")
            }

            Section {
                Toggle("Require Face ID", isOn: $requiresFaceId)
            } footer: {
                Text(
                    "This collection's section in Library stays hidden until unlocked with Face ID. A series it shares with another collection shows blurred there until unlocked. Unlocking lasts for this app session only."
                )
            }

            Section {
                Members
            } header: {
                if phase == .content {
                    Text("^[\(vm.members.count) series](inflect: true)")
                } else {
                    Text("Series")
                }
            } footer: {
                if phase == .content {
                    Text("Removing a series here leaves it in your library.")
                }
            }
        }
        .task {
            guard let id = collection.id else { return }
            await vm.loadMembers(for: id)
        }
        .navigationTitle(collection.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $route) { DetailsScreen(entry: $0) }
        .onChange(of: hideFromHome) { _, value in
            guard let id = collection.id else { return }
            Task { await vm.setHideFromHome(value, for: id) }
        }
        .onChange(of: requiresFaceId) { _, value in
            guard let id = collection.id else { return }
            Task { await vm.setRequiresFaceId(value, for: id) }
        }
        .alert(
            "Remove \(removing?.title ?? "")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { member in
            Button("Remove", role: .destructive) {
                if let id = collection.id {
                    Task { await vm.remove(member.id, from: id) }
                }
                removing = nil
            }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: { member in
            if member.inLibrary {
                Text("It stays in your library.")
            } else {
                Text("This series is no longer in your library.")
            }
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

    private var phase: LoadPhase {
        if vm.isLoadingMembers && vm.members.isEmpty { return .pending }
        return vm.members.isEmpty ? .empty : .content
    }

    @ViewBuilder
    private var Members: some View {
        switch phase {
        case .pending:
            MembersSkeleton

        case .empty:
            ContentUnavailableView {
                Label("No Series", systemImage: "books.vertical")
            } description: {
                Text("Add a series to this collection from its own screen.")
            }

        default:
            ForEach(vm.members) { member in
                MemberRow(member)
                    .swipeActions(edge: .trailing) {
                        Button("Remove", systemImage: "minus.circle", role: .destructive) {
                            removing = member
                        }
                    }
            }
        }
    }

    private func MemberRow(_ member: CollectionSettingsViewModel.Member) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            CoverImage(url: member.cover)
                .frame(width: Layout.coverWidth, height: Layout.coverHeight)
                .clipped()
                .clipShape(.rect(cornerRadius: dimensions.radius.radius8, style: .continuous))

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(member.title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(2)

                if !member.inLibrary {
                    Text("Not in your library")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)
        }
        .contentShape(.rect)
        .tappable { route = .library(member.id) }
    }

    private var MembersSkeleton: some View {
        VStack(spacing: dimensions.spacing.space16) {
            ForEach(0..<Layout.skeletonRows, id: \.self) { index in
                HStack(spacing: dimensions.spacing.space12) {
                    RoundedRectangle(
                        cornerRadius: dimensions.radius.radius8, style: .continuous
                    )
                    .fill(.quaternary)
                    .frame(width: Layout.coverWidth, height: Layout.coverHeight)

                    Capsule()
                        .fill(.quaternary)
                        .frame(
                            width: Layout.skeletonTitleWidths[
                                index % Layout.skeletonTitleWidths.count],
                            height: Layout.skeletonBarHeight)

                    Spacer(minLength: 0)
                }
            }
        }
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
