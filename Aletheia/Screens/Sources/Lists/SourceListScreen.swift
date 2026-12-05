//
//  SourceListScreen.swift
//  Aletheia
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
    @State private var removing: SourceIndex.Entry?
    @State private var confirmingRefresh = false

    var body: some View {
        Prompts
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: searchText)
            .task {
                let vm =
                    vm
                    ?? SourceListViewModel(
                        database: database, lists: compositor.lists, list: list,
                        installer: compositor.installer)
                self.vm = vm
                await vm.load()
            }
    }

    private var Surface: some View {
        Content
            .frame(maxHeight: .infinity, alignment: .top)
            .wallpaper()
            .searchable(
                text: $searchText, placement: .navigationBarDrawer,
                prompt: "Search this source list"
            )
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .navigationTitle(list.name)
            .navigationSubtitle(LastChecked)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Check for Updates", systemImage: "arrow.clockwise") {
                        confirmingRefresh = true
                    }
                    .labelStyle(.iconOnly)
                    .disabled(vm?.isRefreshing ?? true)
                }
            }
            .refreshable { await vm?.refresh() }
    }

    private var Content: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: dimensions.spacing.space16) {
                if let vm, let failure = vm.loadFailure {
                    Unavailable(failure, vm: vm)
                } else if let vm, vm.isLoading, vm.entries.isEmpty {
                    Spinner()
                        .padding(.top, dimensions.spacing.space32)
                } else if let vm, filtered(vm).isEmpty {
                    Empty
                } else if let vm {
                    LazyVStack(spacing: dimensions.spacing.space8) {
                        ForEach(filtered(vm)) { entry in
                            Row(entry, vm: vm)
                        }
                    }

                    Dropped(vm)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space8)
        }
    }

    private var Prompts: some View {
        Reports
            .alert(
                vm?.failure?.title ?? "",
                isPresented: failing,
                presenting: vm?.failure
            ) { _ in
                Button("OK", role: .cancel) {}
            } message: { failure in
                Text(failure.sentence)
            }
    }

    private var Reports: some View {
        Removal
            .alert(list.name, isPresented: reporting, presenting: vm?.outcome) { _ in
                Button("OK", role: .cancel) {}
            } message: { outcome in
                Text(outcome)
            }
    }

    private var Removal: some View {
        Refresh
            .alert("Remove \(removing?.name ?? "Source")?", isPresented: confirmingRemoval) {
                Button("Remove", role: .destructive) {
                    if let entry = removing { Task { await vm?.remove(entry.slug) } }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(removalWarning)
            }
    }

    private var Refresh: some View {
        Surface
            .alert("Check for Updates?", isPresented: $confirmingRefresh) {
                Button("Check") { Task { await vm?.refresh() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(refreshExplanation)
            }
            .sheet(item: $pending) { entry in
                InstallSourceSheet(
                    entry: entry, listURL: list.record.url, elsewhere: elsewhere(entry)
                ) {
                    Task { await vm?.reload() }
                }
            }
    }

    private var confirmingRemoval: Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }

    private var reporting: Binding<Bool> {
        Binding(get: { vm?.outcome != nil }, set: { if !$0 { vm?.outcome = nil } })
    }

    private var failing: Binding<Bool> {
        Binding(get: { vm?.failure != nil }, set: { if !$0 { vm?.failure = nil } })
    }

    private var removalWarning: String {
        let name = removing?.name ?? "This source"
        return
            "\(name) is deleted for good. Your series keep their chapters and reading progress, and show as disconnected until you reconnect them from Settings > Backup & Transfer."
    }

    private var refreshExplanation: String {
        "Reloads \(list.name) and reports which of your installed sources have a newer version. Nothing is installed without asking."
    }

    private var LastChecked: Text {
        guard let checked = vm?.refreshedDate else { return Text("") }
        return Text("Checked \(checked, style: .relative) ago")
    }

    private var Empty: some View {
        Group {
            if searchText.isEmpty {
                UnavailableView("No Sources Yet", systemImage: "puzzlepiece.extension") {
                    Text("This source list doesn't publish any sources yet.")
                } actions: {
                    Button("Check for Updates") { confirmingRefresh = true }
                        .buttonStyle(.glassProminent)
                        .tint(.brand)
                        .disabled(vm?.isRefreshing ?? true)
                }
            } else {
                UnavailableView.search(text: searchText)
            }
        }
        .padding(.top, dimensions.spacing.space32)
    }

    private func Unavailable(_ failure: Failure, vm: SourceListViewModel) -> some View {
        UnavailableView(failure.title, systemImage: "exclamationmark.triangle") {
            Text(failure.message)
        } actions: {
            if failure.isRetryable {
                Button("Try Again") { Task { await vm.load() } }
                    .buttonStyle(.glassProminent)
                    .tint(.brand)
            }
        }
        .padding(.top, dimensions.spacing.space32)
    }

    @ViewBuilder
    private func Row(_ entry: SourceIndex.Entry, vm: SourceListViewModel) -> some View {
        SourceListRow(
            entry: entry,
            state: vm.state(for: entry),
            isRemoving: vm.isRemoving,
            onAct: { pending = entry },
            onRemove: { removing = entry }
        )
    }

    @ViewBuilder
    private func Dropped(_ vm: SourceListViewModel) -> some View {
        let dropped = vm.dropped

        if !dropped.isEmpty, searchText.isEmpty {
            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                SectionHeader("No Longer Published")

                Text(
                    dropped.count == 1
                        ? "1 source you installed from this source list isn't in it any more. It keeps working, but nothing here can update it."
                        : "\(dropped.count) sources you installed from this source list aren't in it any more. They keep working, but nothing here can update them."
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

                            if !record.displayedVersionOrSlug.isEmpty {
                                Text(record.displayedVersionOrSlug)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }

                        Spacer()
                    }
                    .padding(dimensions.spacing.space12)
                    .background(
                        Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius16)
                    )
                    .opacity(0.5)
                }
            }
        }
    }

    private func elsewhere(_ entry: SourceIndex.Entry) -> String? {
        guard case .elsewhere(let host) = vm?.state(for: entry) else { return nil }
        return host
    }

    private func filtered(_ vm: SourceListViewModel) -> [SourceIndex.Entry] {
        guard !searchText.isEmpty else { return vm.entries }
        return vm.entries.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || $0.slug.localizedCaseInsensitiveContains(searchText)
        }
    }
}

struct SourceListRow: View {
    let entry: SourceIndex.Entry
    let state: SourceListViewModel.State
    var isRemoving: Bool = false
    var onAct: () -> Void
    var onRemove: () -> Void

    @Environment(\.dimensions) private var dimensions

    var body: some View {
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

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Action
        }
        .padding(dimensions.spacing.space12)
        .background(Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius16))
    }

    @ViewBuilder
    private var Action: some View {
        switch state {
        case .install:
            Glyph("arrow.down.circle", label: "Install \(entry.name)", tone: .brand, action: onAct)

        case .update:
            Glyph("arrow.up.circle", label: "Update \(entry.name)", tone: .brand, action: onAct)

        case .installed:
            HStack(spacing: 0) {
                Glyph("checkmark.circle.fill", label: "Installed", tone: .success, action: nil)

                Glyph(
                    "trash", label: "Remove \(entry.name)", tone: .danger,
                    action: isRemoving ? nil : onRemove)
            }

        case .elsewhere:
            Glyph(
                "arrow.down.circle", label: "Install \(entry.name)", tone: .warning, action: onAct)

        case .blocked:
            Text("Needs a newer version of Aletheia")
                .font(.caption)
                .foregroundStyle(.warning)
                .multilineTextAlignment(.trailing)
        }
    }

    @ViewBuilder
    private func Glyph(
        _ systemImage: String,
        label: String,
        tone: Palette.Tone,
        action: (() -> Void)?
    ) -> some View {
        let face =
            Image(systemName: systemImage)
            .font(.subheadline)
            .foregroundStyle(tone.text)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: dimensions.size.icon20, height: dimensions.size.icon20)
            .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
            .accessibilityLabel(label)

        if let action {
            face
                .contentShape(.rect)
                .tappable(action: action)
        } else {
            face
        }
    }

    private var subtitle: String {
        let flags = entry.languages.map(\.flag).joined()
        return "\(flags) \(entry.version) · \(entry.size.formatted(.byteCount(style: .file)))"
    }
}

#if DEBUG
    private func previewEntry(
        _ name: String,
        adult: Bool = false,
        languages: [LanguageCode] = [.english],
        size: Int = 44_000
    ) -> SourceIndex.Entry {
        SourceIndex.Entry(
            slug: name.lowercased(),
            name: name,
            version: "1.0.0",
            minAppVersion: "1.0.0",
            contractVersion: ContractVersion(major: 1, minor: 0),
            contentRating: adult ? .adult : .mixed,
            languages: languages,
            size: size,
            sha256: String(repeating: "a", count: 64),
            updatedDate: .now,
            downloadURL: URL(string: "https://example.invalid/\(name).althsource")!,
            iconURL: URL(string: "https://example.invalid/\(name).png")!,
            replaces: [],
            builtWith: nil
        )
    }

    #Preview("Row states") {
        ScrollView {
            VStack(spacing: 8) {
                SourceListRow(
                    entry: previewEntry("Not Installed"), state: .install,
                    onAct: {}, onRemove: {})

                SourceListRow(
                    entry: previewEntry("Update Ready"), state: .update(from: "0.9.0"),
                    onAct: {}, onRemove: {})

                SourceListRow(
                    entry: previewEntry("Installed"), state: .installed,
                    onAct: {}, onRemove: {})

                SourceListRow(
                    entry: previewEntry("Removing"), state: .installed, isRemoving: true,
                    onAct: {}, onRemove: {})

                SourceListRow(
                    entry: previewEntry("From Another List"),
                    state: .elsewhere(host: "other.example"),
                    onAct: {}, onRemove: {})

                SourceListRow(
                    entry: previewEntry("Needs Newer App"),
                    state: .blocked(.appTooOld("9.0.0")),
                    onAct: {}, onRemove: {})

                SourceListRow(
                    entry: previewEntry("Unsupported Contract"),
                    state: .blocked(.contractUnsupported(ContractVersion(major: 9, minor: 0))),
                    onAct: {}, onRemove: {})

                SourceListRow(
                    entry: previewEntry(
                        "Adult Multilingual", adult: true,
                        languages: [.english, .japanese, .korean, .chinese], size: 325_000),
                    state: .install,
                    onAct: {}, onRemove: {})
            }
            .padding(16)
        }
    }
#endif
