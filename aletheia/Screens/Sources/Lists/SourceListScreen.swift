//
//  SourceListScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import SwiftUI

struct SourceListScreen: View {
    let list: SourceList

    @Environment(\.database) private var database
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var vm: SourceListViewModel?
    @State private var searchText = ""
    @State private var pending: SourceIndex.Entry?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: dimensions.spacing.space16) {
                Searchbar(searchText: $searchText, placeholder: "Search this list")

                if let vm, vm.isLoading, vm.entries.isEmpty {
                    ProgressView()
                        .padding(.top, dimensions.spacing.space32)
                } else if let vm, filtered(vm).isEmpty {
                    Empty
                } else if let vm {
                    GlassEffectContainer(spacing: dimensions.spacing.space4) {
                        LazyVStack(spacing: dimensions.spacing.space8) {
                            ForEach(filtered(vm)) { entry in
                                Row(entry, vm: vm)
                            }
                        }
                    }

                    Dropped(vm)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.screenMargin)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .wallpaper()
        .navigationTitle(list.name)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await vm?.refresh() }
        .sheet(item: $pending) { entry in
            InstallSourceSheet(
                entry: entry, listURL: list.record.url, elsewhere: elsewhere(entry)
            ) {
                Task { await vm?.reload() }
            }
        }
        .alert(
            list.name,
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
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: searchText)
        .task {
            let vm =
                vm ?? SourceListViewModel(database: database, lists: compositor.lists, list: list)
            self.vm = vm
            await vm.load()
        }
    }

    private var Empty: some View {
        ContentUnavailableView {
            Label("Nothing to Install", systemImage: "puzzlepiece.extension")
        } description: {
            Text(
                searchText.isEmpty
                    ? "This list doesn't publish any sources yet."
                    : "No source in this list matches \"\(searchText)\".")
        }
        .padding(.top, dimensions.spacing.space32)
    }

    @ViewBuilder
    private func Row(_ entry: SourceIndex.Entry, vm: SourceListViewModel) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            SourceIcon(
                entry.iconURL, size: dimensions.size.icon40,
                cornerRadius: dimensions.radius.radius8)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                HStack(spacing: dimensions.spacing.space4) {
                    Text(entry.name)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .lineLimit(1)

                    if entry.adult { AdultBadge() }
                }

                Text(subtitle(entry))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Action(entry, vm: vm)
        }
        .padding(dimensions.spacing.space12)
        .glassEffect(.regular, in: .rect(cornerRadius: dimensions.radius.radius16))
    }

    @ViewBuilder
    private func Action(_ entry: SourceIndex.Entry, vm: SourceListViewModel) -> some View {
        switch vm.state(for: entry) {
        case .install:
            Pill("Get", tone: .brand) { pending = entry }

        case .update:
            Pill("Update", tone: .brand) { pending = entry }

        case .installed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.success)
                .accessibilityLabel("Installed")

        case .elsewhere:
            Pill("Get", tone: .warning) { pending = entry }

        case .blocked(let reason):
            Text(label(for: reason))
                .font(.caption)
                .foregroundStyle(.warning)
                .multilineTextAlignment(.trailing)
        }
    }

    private func Pill(
        _ title: LocalizedStringKey, tone: Palette.Tone, action: @escaping () -> Void
    ) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tone.text)
            .padding(.horizontal, dimensions.spacing.space12)
            .padding(.vertical, dimensions.spacing.space8)
            .background(tone.subtle, in: .capsule)
            .tappable(action: action)
    }

    @ViewBuilder
    private func Dropped(_ vm: SourceListViewModel) -> some View {
        let dropped = vm.dropped

        if !dropped.isEmpty, searchText.isEmpty {
            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                SectionHeader("No Longer Published")

                Text(
                    "^[\(dropped.count) source](inflect: true) you installed from this list isn't in it any more. They keep working, but nothing here can update them."
                )
                .font(.caption)
                .foregroundStyle(.muted)

                ForEach(dropped, id: \.slug) { record in
                    HStack(spacing: dimensions.spacing.space12) {
                        SourceIcon(
                            URL?.none, size: dimensions.size.icon40,
                            cornerRadius: dimensions.radius.radius8)

                        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                            Text(record.name)
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .lineLimit(1)

                            Text(record.version.isEmpty ? record.slug : record.version)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()
                    }
                    .padding(dimensions.spacing.space12)
                    .glassEffect(.regular, in: .rect(cornerRadius: dimensions.radius.radius16))
                    .opacity(0.5)
                }
            }
        }
    }

    private func elsewhere(_ entry: SourceIndex.Entry) -> String? {
        guard case .elsewhere(let host) = vm?.state(for: entry) else { return nil }
        return host
    }

    private func label(for blocked: SourceIndex.Entry.Blocked) -> String {
        switch blocked {
        case .appTooOld: "Needs a newer Aletheia"
        case .contractUnsupported: "Not supported"
        }
    }

    private func subtitle(_ entry: SourceIndex.Entry) -> String {
        let flags = entry.languages.map(\.flag).joined()
        return "\(flags) \(entry.version) · \(entry.size.formatted(.byteCount(style: .file)))"
    }

    private func filtered(_ vm: SourceListViewModel) -> [SourceIndex.Entry] {
        guard !searchText.isEmpty else { return vm.entries }
        return vm.entries.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || $0.slug.localizedCaseInsensitiveContains(searchText)
        }
    }
}
