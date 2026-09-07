//
//  SourceListsScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import SwiftUI

struct SourceListsScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var vm: SourceListsViewModel?
    @State private var draft = ""
    @State private var isAdding = false
    @State private var pendingTrust: Candidate?
    @State private var route: SourceList?

    private struct Candidate: Identifiable, Hashable {
        let url: URL
        var id: URL { url }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: dimensions.spacing.space8) {
                if let vm, vm.items.isEmpty, !vm.isLoading {
                    Empty
                } else if let vm {
                    GlassEffectContainer(spacing: dimensions.spacing.space4) {
                        LazyVStack(spacing: dimensions.spacing.space8) {
                            ForEach(vm.items) { list in
                                Row(list)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.screenMargin)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .wallpaper()
        .navigationTitle("Source Lists")
        .toolbarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add List", systemImage: "plus") { present() }
            }
        }
        .refreshable { await vm?.refresh() }
        .alert("Add Source List", isPresented: $isAdding) {
            TextField("https://example.com/index.json", text: $draft)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)

            Button("Continue") { confirm() }
            Button("Cancel", role: .cancel) { draft = "" }
        } message: {
            Text("Paste the address of a source list.")
        }
        .sheet(item: $pendingTrust) { candidate in
            TrustListSheet(url: candidate.url) { _ in
                Task { await vm?.load() }
            }
        }
        .navigationDestination(item: $route) { list in
            SourceListScreen(list: list)
        }
        .alert(
            "Source Lists",
            isPresented: Binding(
                get: { vm?.outcome != nil },
                set: { if !$0 { vm?.outcome = nil } }),
            presenting: vm?.outcome
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { outcome in
            Text(outcome)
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
                vm ?? SourceListsViewModel(database: compositor.database, lists: compositor.lists)
            self.vm = vm
            vm.start()
        }
    }

    private var Empty: some View {
        ContentUnavailableView {
            Label("No Source Lists Yet", systemImage: "list.bullet.rectangle")
        } description: {
            Text("A source list is where sources come from. Add one to browse and install them.")
        } actions: {
            Button("Add a Source List") { present() }
                .buttonStyle(.glassProminent)
                .tint(.brand)
        }
        .padding(.top, dimensions.spacing.space32)
    }

    @ViewBuilder
    private func Row(_ list: SourceList) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(list.name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)

                Subtitle(list)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(dimensions.spacing.space12)
        .glassEffect(.regular, in: .rect(cornerRadius: dimensions.radius.radius16))
        .contentShape(.rect)
        .tappable { route = list }
        .contextMenu {
            Button(role: .destructive) {
                Task { await vm?.remove(list) }
            } label: {
                Label("Remove Source List", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func Subtitle(_ list: SourceList) -> some View {
        let host = list.record.url.host() ?? list.record.url.absoluteString
        let count = list.count == 1 ? "1 source" : "\(list.count) sources"

        if let refreshed = list.record.refreshedDate {
            LiveRelative(date: refreshed) { relative in
                Text("\(host) · \(count) · \(relative)")
            }
        } else {
            Text("\(host) · \(count)")
        }
    }

    private func present() {
        if draft.isEmpty, UIPasteboard.general.hasURLs, let pasted = UIPasteboard.general.url {
            draft = pasted.absoluteString
        }
        isAdding = true
    }

    private func confirm() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""

        guard let url = URL(string: trimmed), url.scheme == "https" || url.scheme == "http" else {
            return
        }
        pendingTrust = Candidate(url: url)
    }
}
