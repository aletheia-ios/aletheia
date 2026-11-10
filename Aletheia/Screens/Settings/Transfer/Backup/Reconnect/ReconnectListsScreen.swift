//
//  ReconnectListsScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/9/2026.
//

import SwiftUI

struct ReconnectListsScreen: View {
    let missing: [LibraryBackup.SourceEntry]
    var onFinish: () -> Void

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var vm: ReconnectViewModel?
    @State private var pending: Candidate?
    @State private var showingSources = false
    @State private var pushes = 0

    private struct Candidate: Identifiable, Hashable {
        let url: URL
        var id: URL { url }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                if let vm {
                    Text(
                        "Source lists say where each source's package lives. Add the ones this backup used, then install the sources on the next screen."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.muted)

                    if vm.listRows.isEmpty, !vm.isLoading {
                        Empty
                    } else {
                        ForEach(vm.listRows) { row in
                            Row(row)
                        }
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space16)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .wallpaper()
        .navigationTitle("Add Source Lists")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Action
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.bottom, dimensions.spacing.space8)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .navigationDestination(isPresented: $showingSources) {
            if let vm {
                ReconnectSourcesScreen(vm: vm, onFinish: onFinish)
            }
        }
        .sheet(item: $pending) { candidate in
            TrustListSheet(url: candidate.url) { _ in
                Task { await vm?.load() }
            }
        }
        .task {
            guard vm == nil else { return }
            let model = ReconnectViewModel(
                lists: compositor.lists, registry: compositor.registry, missing: missing)
            vm = model
            await model.load()
        }
    }

    private var Empty: some View {
        UnavailableView("No Source Lists to Add", systemImage: "checkmark.circle") {
            Text("This backup didn't record a source list for any of its sources.")
        }
    }

    private func Row(_ row: ReconnectViewModel.ListRow) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: row.added ? "checkmark.circle.fill" : "plus.circle")
                .font(.title3)
                .foregroundStyle(row.added ? .success : .brand)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(row.name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)

                Text("\(row.host) · supplies ^[\(row.supplies) source](inflect: true)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            if row.added {
                Text("Added")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(dimensions.spacing.space12)
        .background(Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius16))
        .contentShape(.rect)
        .tappable { pending = Candidate(url: row.url) }
        .disabled(row.added)
    }

    @ViewBuilder
    private var Action: some View {
        if let vm {
            VStack(spacing: dimensions.spacing.space8) {
                if !vm.pendingLists.isEmpty {
                    Text(
                        vm.pendingLists.count == 1
                            ? "1 source list still to add. Sources it supplies can't be installed until then."
                            : "\(vm.pendingLists.count) source lists still to add. Sources they supply can't be installed until then."
                    )
                    .font(.caption)
                    .foregroundStyle(.muted)
                    .multilineTextAlignment(.center)
                }

                ActionSlab(icon: "arrow.right", label: "Continue") {
                    pushes += 1
                    showingSources = true
                }
            }
        }
    }
}
