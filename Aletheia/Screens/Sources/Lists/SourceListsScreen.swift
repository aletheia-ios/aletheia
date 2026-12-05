//
//  SourceListsScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import SwiftUI

struct SourceListsScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var vm: SourceListsViewModel?
    @State private var searchText = ""
    @State private var draft = ""
    @State private var isAdding = false
    @State private var isInvalid = false
    @State private var pendingTrust: Candidate?
    @State private var pendingRemoval: SourceList?
    @State private var route: SourceList?

    private struct Candidate: Identifiable, Hashable {
        let url: URL
        var id: URL { url }
    }

    var body: some View {
        Prompts
            .task {
                let vm =
                    vm
                    ?? SourceListsViewModel(database: compositor.database, lists: compositor.lists)
                self.vm = vm
                vm.start()
            }
    }

    private var Prompts: some View {
        Reports
            .alert(vm?.failure?.title ?? "", isPresented: failing, presenting: vm?.failure) { _ in
                Button("OK", role: .cancel) {}
            } message: { failure in
                Text(failure.sentence)
            }
    }

    private var Reports: some View {
        Adding
            .alert("Source Lists", isPresented: reporting, presenting: vm?.outcome) { _ in
                Button("OK", role: .cancel) {}
            } message: { outcome in
                Text(outcome)
            }
    }

    private var Removal: some View {
        Surface
            .alert(
                "Remove \(pendingRemoval?.name ?? "Source List")?",
                isPresented: Binding(
                    get: { pendingRemoval != nil },
                    set: { if !$0 { pendingRemoval = nil } }),
                presenting: pendingRemoval
            ) { list in
                Button("Remove", role: .destructive) {
                    Task { await vm?.remove(list) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text(
                    "Sources you installed from it stay installed, but won't get updates from it any more."
                )
            }
            .alert("Not a Valid Address", isPresented: $isInvalid) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("A source list address starts with https://.")
            }
    }

    private var Adding: some View {
        Removal
            .alert("Add Source List", isPresented: $isAdding) {
                TextField("https://.../index.json", text: $draft)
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
    }

    private var Surface: some View {
        Content
            .frame(maxHeight: .infinity, alignment: .top)
            .wallpaper()
            .searchable(
                text: $searchText, placement: .navigationBarDrawer,
                prompt: "Search your source lists"
            )
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .navigationTitle("Source Lists")
            .navigationSubtitle("Where your sources come from")
            .toolbarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add Source List", systemImage: "plus") { present() }
                }
            }
            .refreshable { await vm?.refresh() }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: searchText)
    }

    private var Content: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: dimensions.spacing.space16) {
                if let vm, vm.items.isEmpty, !vm.isLoading {
                    Empty
                } else if let vm, filtered(vm).isEmpty {
                    NoMatches
                } else if let vm {
                    LazyVStack(spacing: dimensions.spacing.space8) {
                        ForEach(filtered(vm)) { list in
                            Row(list)
                        }
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space8)
        }
    }

    private var reporting: Binding<Bool> {
        Binding(get: { vm?.outcome != nil }, set: { if !$0 { vm?.outcome = nil } })
    }

    private var failing: Binding<Bool> {
        Binding(get: { vm?.failure != nil }, set: { if !$0 { vm?.failure = nil } })
    }

    private var NoMatches: some View {
        UnavailableView.search(text: searchText)
            .padding(.top, dimensions.spacing.space32)
    }

    private var Empty: some View {
        UnavailableView("No Source Lists Yet", systemImage: "list.bullet.rectangle") {
            Text(
                "Lists are published by the people who make sources. Tap a list's add link to add it here, or paste its address."
            )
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
        .background(Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius16))
        .contentShape(.rect)
        .tappable { route = list }
        .contextMenu {
            Button(role: .destructive) {
                pendingRemoval = list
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

    private func filtered(_ vm: SourceListsViewModel) -> [SourceList] {
        guard !searchText.isEmpty else { return vm.items }
        return vm.items.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || ($0.record.url.host()?.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }

    private func present() {
        if draft.isEmpty, UIPasteboard.general.hasURLs, let pasted = UIPasteboard.general.url {
            draft = pasted.absoluteString
        }
        isAdding = true
    }

    private func confirm() {
        defer { draft = "" }
        guard let url = SourceLists.candidate(typed: draft) else {
            isInvalid = true
            return
        }
        pendingTrust = Candidate(url: url)
    }
}
