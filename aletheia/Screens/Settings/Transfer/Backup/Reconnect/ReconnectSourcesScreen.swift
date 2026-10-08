//
//  ReconnectSourcesScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/9/2026.
//

import SwiftUI

struct ReconnectSourcesScreen: View {
    let vm: ReconnectViewModel
    var onFinish: () -> Void

    @Environment(\.dimensions) private var dimensions

    @State private var pending: Candidate?
    @State private var confirmingDone = false

    private struct Candidate: Identifiable, Hashable {
        let entry: SourceIndex.Entry
        let listURL: URL
        var id: String { entry.slug }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                Text(
                    "Your series and reading progress are already restored. Each source below remains disconnected, and its series can't be opened or updated, until its package is installed."
                )
                .font(.subheadline)
                .foregroundStyle(.muted)

                if vm.sourceRows.isEmpty, !vm.isLoading {
                    Empty
                } else {
                    ForEach(vm.sourceRows) { row in
                        Row(row)
                    }
                }

                if !vm.unmapped.isEmpty {
                    Text(
                        "To install a source that isn't in any source list you've added, add its source list by address from Sources."
                    )
                    .font(.caption)
                    .foregroundStyle(.muted)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space16)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .wallpaper()
        .navigationTitle("Install Sources")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            ActionSlab(icon: "xmark", label: "Close") {
                if vm.remaining.isEmpty { onFinish() } else { confirmingDone = true }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space8)
        }
        .sheet(item: $pending) { candidate in
            InstallSourceSheet(entry: candidate.entry, listURL: candidate.listURL) {
                Task { await vm.load() }
            }
        }
        .alert("Sources Still Disconnected", isPresented: $confirmingDone) {
            Button("Keep Installing", role: .cancel) {}
            Button("Leave for Now", role: .destructive, action: onFinish)
        } message: {
            Text(ReconnectViewModel.leaving(vm.remaining.count))
        }
        .task { await vm.load() }
    }

    private var Empty: some View {
        ContentUnavailableView(
            "No Sources to Install",
            systemImage: "checkmark.circle",
            description: Text("Every source this backup used is already here.")
        )
    }

    private func Row(_ row: ReconnectViewModel.SourceRow) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: glyph(row.state))
                .font(.title3)
                .foregroundStyle(tint(row.state))
                .frame(width: dimensions.size.icon24)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                HStack(spacing: dimensions.spacing.space4) {
                    Text(row.name)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .lineLimit(1)

                    if row.adult { AdultBadge() }
                }

                Text(detail(row.state))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(dimensions.spacing.space12)
        .background(Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius16))
        .opacity(isActionable(row.state) ? 1 : 0.6)
        .contentShape(.rect)
        .tappable { open(row) }
        .disabled(!isActionable(row.state))
    }

    private func open(_ row: ReconnectViewModel.SourceRow) {
        switch row.state {
        case .ready(let entry, let listURL), .renamed(let entry, let listURL, _):
            pending = Candidate(entry: entry, listURL: listURL)
        case .installed, .blocked, .unmapped:
            break
        }
    }

    private func isActionable(_ state: ReconnectViewModel.State) -> Bool {
        switch state {
        case .ready, .renamed: true
        case .installed, .blocked, .unmapped: false
        }
    }

    private func glyph(_ state: ReconnectViewModel.State) -> String {
        switch state {
        case .installed: "checkmark.circle.fill"
        case .ready: "arrow.down.circle"
        case .renamed: "arrow.triangle.branch"
        case .blocked: "exclamationmark.triangle"
        case .unmapped: "questionmark.circle"
        }
    }

    private func tint(_ state: ReconnectViewModel.State) -> Color {
        switch state {
        case .installed: .success
        case .ready, .renamed: .brand
        case .blocked: .warning
        case .unmapped: .secondary
        }
    }

    private func detail(_ state: ReconnectViewModel.State) -> String {
        switch state {
        case .installed:
            "Installed"
        case .ready(let entry, let listURL):
            "\(listURL.host() ?? listURL.absoluteString) · v\(entry.version)"
        case .renamed(let entry, _, _):
            "Now published as \(entry.name)"
        case .blocked(.appTooOld(let version)):
            "Needs Aletheia \(version) or newer"
        case .blocked(.contractUnsupported):
            "Built for a newer version of the app"
        case .unmapped:
            "Not in any source list you've added"
        }
    }
}
