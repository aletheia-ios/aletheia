//
//  MigrationScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct MigrationScreen<Entry: MigrationEntry, Saved: View>: View {
    let composer: MigrationComposer<Entry>
    let title: String
    let from: String
    let action: String
    let unsaved: String
    let loading: String
    let onFinish: () -> Void
    @ViewBuilder let saved: (MigrationRow<Entry>) -> Saved

    @State private var searchingAll = false
    @State private var confirmingClose = false
    @State private var confirmingSearch = false
    @State private var confirmingSaveExact = false
    @State private var savingExact: Task<Void, Never>?
    @State private var confirmsSearch = true
    @State private var showingProgress = false

    @Environment(\.dimensions) private var dimensions
    @Namespace private var glass

    private enum Phase: Equatable {
        case loading
        case failed(String)
        case empty
        case queue
    }

    private var phase: Phase {
        if composer.loading {
            .loading
        } else if !composer.loaded, let failure = composer.loadFailure {
            .failed(failure)
        } else if !composer.loaded {
            .loading
        } else if composer.rows.isEmpty {
            .empty
        } else {
            .queue
        }
    }

    var body: some View {
        ZStack {
            switch phase {
            case .loading:
                Loading
                    .transition(.opacity)
            case .failed(let reason):
                Failed(reason)
                    .transition(.opacity)
            case .empty:
                Empty
                    .transition(.opacity)
            case .queue:
                Queue
                    .transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .sensoryFeedback(.success, trigger: composer.savedCount) { old, new in new > old }
        .sensoryFeedback(.impact(weight: .light), trigger: composer.skippedCount)
        .navigationTitle(title)
        .navigationSubtitle(
            phase == .queue
                ? Text("\(composer.savedCount) of \(composer.rows.count) saved") : Text("")
        )
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Close", systemImage: "xmark") {
                    if phase == .queue {
                        confirmingClose = true
                    } else {
                        onFinish()
                    }
                }
                .labelStyle(.iconOnly)
            }
            if phase == .queue {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Progress", systemImage: "chart.pie") { showingProgress = true }
                        Button("Search Page", systemImage: "doc.text.magnifyingglass") {
                            if confirmsSearch {
                                confirmingSearch = true
                            } else {
                                searchPage()
                            }
                        }
                        .disabled(searchingAll || savingExact != nil || unsearched == 0)
                        if let savingExact {
                            Button("Stop Saving", systemImage: "stop.fill") { savingExact.cancel() }
                        } else {
                            Button("Save Exact Matches", systemImage: "checkmark.circle") {
                                confirmingSaveExact = true
                            }
                            .disabled(searchingAll || exactCount == 0)
                        }
                    } label: {
                        if searchingAll || savingExact != nil {
                            Spinner()
                        } else {
                            Label("More", systemImage: "ellipsis")
                                .labelStyle(.iconOnly)
                        }
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                }
            }
        }
        .task {
            guard !composer.loaded, !composer.loading, composer.loadFailure == nil else { return }
            await composer.start()
        }
        .sheet(isPresented: $showingProgress) {
            MigrationProgressSheet(composer: composer, title: title, from: from)
        }
        .alert("Search Current Page?", isPresented: $confirmingSearch) {
            Button("Search Page", action: searchPage)
            Button("Search Page and Don't Ask Again") {
                confirmsSearch = false
                searchPage()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                unsearched == 1
                    ? "1 title on this page will be searched across your selected sources."
                    : "\(unsearched) titles on this page will be searched across your selected sources."
            )
        }
        .alert(
            exactCount == 1 ? "Save 1 Series?" : "Save \(exactCount) Series?",
            isPresented: $confirmingSaveExact
        ) {
            Button("Save", action: saveExact)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only series with a single title match on this page will be saved.")
        }
        .alert("End \(action) Session?", isPresented: $confirmingClose) {
            Button("End Session", role: .destructive, action: onFinish)
            Button("Keep Going", role: .cancel) {}
        } message: {
            Text(closeSummary)
        }
    }

    private var Loading: some View {
        ContentUnavailableView {
            VStack(spacing: dimensions.spacing.space16) {
                BackupPhaseIcon(systemImage: nil, tint: .brand, isSpinning: true, namespace: glass)
                Text("Loading Series")
                    .font(.subheadline)
                    .fontWeight(.semibold)
            }
        } description: {
            Text(loading)
                .font(.footnote)
        }
    }

    private func Failed(_ reason: String) -> some View {
        UnavailableView("Couldn't Load Series", systemImage: "exclamationmark.triangle") {
            Text(reason)
        } actions: {
            Button("Try Again") { Task { await composer.start() } }
                .buttonStyle(.glassProminent)
                .tint(.brand)
        }
    }

    private var Empty: some View {
        UnavailableView("Nothing to \(action)", systemImage: "tray") {
            Text("There are no series to \(action.lowercased()).")
        } actions: {
            Button("Done", action: onFinish)
                .buttonStyle(.glassProminent)
                .tint(.brand)
        }
    }

    private var Queue: some View {
        ScrollView {
            LazyVStack(spacing: dimensions.spacing.space12) {
                ForEach(composer.currentPageRows) { row in
                    MigrationRowView(
                        row: row,
                        sourcesBySlug: composer.sourcesBySlug,
                        linkedLabel: composer.label(for: .precheckMatched),
                        saved: saved(row),
                        onSelect: { candidate in composer.select(candidate, for: row.id) },
                        onSave: { Task { await composer.save(row.id) } },
                        onSkip: { composer.skip(row.id) },
                        onUnskip: { composer.unskip(row.id) },
                        onSearch: { query in Task { await composer.search(row.id, query: query) } }
                    )
                    .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .id(composer.filter)
            .transition(
                .asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                )
            )
            .animation(.settle, value: composer.filter)
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space12)
        }
        .scrollIndicators(.hidden)
        .overlay {
            if composer.filter == .remaining, composer.count(for: .remaining) == 0 {
                UnavailableView("Nothing Left", systemImage: "checkmark.circle") {
                    Text("Every series has been saved or skipped.")
                } actions: {
                    Button("End Session", action: onFinish)
                        .buttonStyle(.glassProminent)
                        .tint(.brand)
                }
            }
        }
        .safeAreaInset(edge: .top) {
            VStack(spacing: dimensions.spacing.space8) {
                FilterPills

                if composer.pageCount > 1 {
                    Pager
                }
            }
            .background(.canvas)
        }
    }

    private var unsearched: Int {
        composer.currentPageRows.count { $0.match == .idle && !$0.covered }
    }

    private var exactCount: Int { composer.exactOnCurrentPage.count }

    private func saveExact() {
        savingExact = Task {
            await composer.saveExactOnCurrentPage()
            savingExact = nil
        }
    }

    private func searchPage() {
        searchingAll = true
        Task {
            await composer.searchAllOnCurrentPage()
            searchingAll = false
        }
    }

    private var closeSummary: String {
        let total = composer.rows.count
        let saved = composer.savedCount
        let skipped = composer.skippedCount

        var summary = "\(saved) of \(total) saved"
        if skipped > 0 {
            summary += ", \(skipped) skipped"
        }
        summary += ". Anything left unsaved won't be \(unsaved)."
        return summary
    }

    private var Pager: some View {
        HStack {
            Turn("Previous", glyph: "chevron.left", by: -1, enabled: composer.page > 0)
            Spacer()
            Text("Page \(composer.page + 1) of \(composer.pageCount)")
                .font(.caption)
                .foregroundStyle(.muted)
                .contentTransition(.numericText())
            Spacer()
            Turn(
                "Next", glyph: "chevron.right", by: 1,
                enabled: composer.page < composer.pageCount - 1)
        }
        .padding(.horizontal, dimensions.screenMargin)
        .frame(minHeight: dimensions.touchTarget)
        .sensoryFeedback(.selection, trigger: composer.page)
    }

    private func Turn(_ label: String, glyph: String, by step: Int, enabled: Bool) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            if step < 0 { Image(systemName: glyph) }
            Text(label)
            if step > 0 { Image(systemName: glyph) }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(enabled ? AnyShapeStyle(Palette.brandText) : AnyShapeStyle(.tertiary))
        .frame(minHeight: dimensions.touchTarget)
        .contentShape(.rect)
        .tappable {
            withAnimation(.settle) { composer.page += step }
        }
        .disabled(!enabled)
    }

    private var FilterPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: dimensions.spacing.space8) {
                ForEach(composer.filters) { filter in
                    FilterPill(filter)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
        }
        .padding(.top, dimensions.spacing.space8)
    }

    private func FilterPill(_ filter: MigrationComposer<Entry>.RowFilter) -> some View {
        let active = composer.filter == filter
        let count = composer.count(for: filter)

        return Text("\(composer.label(for: filter)) (\(count))")
            .font(.subheadline)
            .fontWeight(active ? .semibold : .regular)
            .foregroundStyle(active ? Palette.brandText : .secondary)
            .padding(.horizontal, dimensions.spacing.space16)
            .frame(minHeight: dimensions.touchTarget)
            .background(
                active ? AnyShapeStyle(Palette.brandSubtle) : AnyShapeStyle(.primary.opacity(0.05)),
                in: .capsule
            )
            .contentShape(.capsule)
            .tappable { composer.filter = filter }
            .accessibilityAddTraits(active ? .isSelected : [])
    }
}

extension MigrationScreen where Saved == MigrationSavedLabel {
    init(
        composer: MigrationComposer<Entry>,
        mode: OriginMigrationMode,
        from: String,
        onFinish: @escaping () -> Void
    ) {
        self.init(
            composer: composer,
            title: mode.progressLabel,
            from: from,
            action: mode.label,
            unsaved: mode.savedLabel.lowercased(),
            loading: "Finding the series to \(mode.label.lowercased()).",
            onFinish: onFinish
        ) { row in
            MigrationSavedLabel(
                label: mode.savedLabel,
                source: row.match.selected.flatMap {
                    composer.sourcesBySlug[$0.sourceSlug]?.descriptor.name
                }
            )
        }
    }
}
