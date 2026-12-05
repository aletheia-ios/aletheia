//
//  SearchResultsGrid.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import SwiftUI

struct SearchResultsGrid: View {
    let vm: SearchGridViewModel
    let onOpen: (SeriesStub) -> Void

    @Environment(\.dimensions) private var dimensions
    @AppStorage(Preferences.Key.gridColumns) private var gridColumns = Preferences.Default
        .gridColumns
    @State private var currentPage = 1

    private enum Layout {
        static let skeletonCount = 12
        static let idleIcon: CGFloat = 72
        static let pageVisibility = 0.1
    }

    private var phase: LoadPhase? {
        if vm.isIdle {
            nil
        } else if vm.isLoading, vm.entries.isEmpty {
            .pending
        } else if vm.failure != nil, vm.entries.isEmpty {
            .failed
        } else if vm.entries.isEmpty {
            .empty
        } else {
            .content
        }
    }

    var body: some View {
        Group {
            switch phase {
            case nil:
                Idle
                    .padding(.top, dimensions.spacing.space48)
            case .pending:
                Skeleton
            case .failed:
                UnavailableView(
                    vm.failure?.title ?? "Couldn't Load",
                    systemImage: "exclamationmark.triangle"
                ) {
                    Text(vm.failure?.message ?? "")
                } actions: {
                    if vm.failure?.isRetryable == true {
                        Button("Try Again") { vm.retry() }
                    }
                }
                .padding(.top, dimensions.spacing.space48)
            case .empty:
                UnavailableView("No Results", systemImage: "magnifyingglass") {
                    Text(emptyReason)
                } actions: {
                    if !vm.applied.isEmpty {
                        Button("Clear Filters") { vm.clearFilters() }
                    }
                }
                .padding(.top, dimensions.spacing.space48)
            case .content:
                Grid
            }
        }
        .transition(.opacity)
        .animation(.settle, value: phase)
    }

    private var Idle: some View {
        VStack(spacing: dimensions.spacing.space16) {
            SourceIcon(
                vm.sourceIcon, size: Layout.idleIcon,
                cornerRadius: dimensions.radius.radius16)

            VStack(spacing: dimensions.spacing.space8) {
                Text(vm.sourceName)
                    .font(.title3)
                    .fontWeight(.semibold)

                Text(vm.sourceDescription)
                    .font(.footnote)
                    .foregroundStyle(.muted)
            }

            Text(vm.supportsRefine ? "Type to search, or refine to browse." : "Type to search.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, dimensions.spacing.space4)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, dimensions.screenMargin)
        .frame(maxWidth: .infinity)
    }

    private var emptyReason: String {
        let query = vm.searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        return switch (query.isEmpty, vm.applied.isEmpty) {
        case (true, true): "\(vm.sourceName) returned nothing."
        case (true, false): "No series match these filters."
        case (false, true): "Nothing matched \"\(query)\"."
        case (false, false): "Nothing matched \"\(query)\" with these filters."
        }
    }

    private var Grid: some View {
        let grouped = Dictionary(grouping: vm.entries, by: \.page)
            .sorted { $0.key < $1.key }

        return VStack(spacing: dimensions.spacing.space16) {
            ForEach(grouped, id: \.key) { page, items in
                PageSection(
                    page: page,
                    entries: items,
                    columnCount: gridColumns,
                    blursAdult: vm.blursAdult,
                    vm: vm,
                    onOpen: onOpen
                )
                .equatable()
                .onScrollVisibilityChange(threshold: Layout.pageVisibility) { visible in
                    guard visible, currentPage != page else { return }
                    AppLog.shared.log(
                        "page indicator for '\(vm.source.descriptor.slug)' \(currentPage) -> \(page)",
                        category: .search)
                    currentPage = page
                }
                .onGeometryChange(for: Int.self) {
                    Int($0.size.height.rounded())
                } action: {
                    old, new in
                    guard old != new else { return }
                    AppLog.shared.log(
                        "page \(page) height for '\(vm.source.descriptor.slug)' \(old) -> \(new)",
                        category: .search)
                }
            }

            if vm.hasMore {
                Spinner()
                    .opacity(vm.isLoadingMore ? 1 : 0)
                    .accessibilityIdentifier("search.loading-more")
                    .frame(maxWidth: .infinity)
                    .frame(height: dimensions.size.control)
            }

            if grouped.count > 1 {
                PageFooter(count: grouped.count)
            }
        }
    }

    private func PageFooter(count: Int) -> some View {
        Text("Page \(currentPage) of \(count)")
            .font(.caption)
            .foregroundStyle(.muted)
            .contentTransition(.numericText())
            .animation(.smooth(duration: 0.3), value: currentPage)
            .frame(maxWidth: .infinity)
            .padding(.vertical, dimensions.spacing.space8)
    }

    private var Skeleton: some View {
        LazyVGrid(
            columns: PageSection.columns(gridColumns, spacing: dimensions.spacing.space12),
            spacing: dimensions.spacing.space16
        ) {
            ForEach(0..<Layout.skeletonCount, id: \.self) { _ in
                SourceCard()
            }
        }
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct PageSection: View, Equatable {
    let page: Int
    let entries: [GridEntry]
    let columnCount: Int
    let blursAdult: Bool
    let vm: SearchGridViewModel
    let onOpen: (SeriesStub) -> Void

    @Environment(\.dimensions) private var dimensions

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.page == rhs.page && lhs.columnCount == rhs.columnCount
            && lhs.blursAdult == rhs.blursAdult && lhs.entries == rhs.entries
    }

    static func columns(_ count: Int, spacing: CGFloat) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: spacing), count: max(1, count))
    }

    var body: some View {
        VStack(spacing: dimensions.spacing.space12) {
            if page > 1 { PageDivider }

            LazyVGrid(
                columns: Self.columns(columnCount, spacing: dimensions.spacing.space12),
                spacing: dimensions.spacing.space16
            ) {
                ForEach(entries) { entry in
                    SourceCard(
                        stub: entry.stub,
                        source: vm.source,
                        match: vm.match(for: entry.stub),
                        obscured: vm.obscures(entry.stub)
                    )
                    .tappable { onOpen(entry.stub) }
                    .onAppear {
                        if vm.prefetchIDs.contains(entry.id) { vm.loadMore() }
                    }
                }
            }
        }
    }

    private var PageDivider: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Rectangle().fill(.border).frame(height: 1)
            Text("\(page)")
                .font(.caption2)
                .fontWeight(.medium)
                .foregroundStyle(.muted)
            Rectangle().fill(.border).frame(height: 1)
        }
        .padding(.vertical, dimensions.spacing.space32)
    }
}

struct SearchGridControls: View {
    let vm: SearchGridViewModel
    let onRefine: () -> Void

    private enum Layout {
        static let dot: CGFloat = 10
        static let dotBorder: CGFloat = 2
        static let dotInset: CGFloat = 2
    }

    var body: some View {
        if vm.supportsSort || vm.supportsRefine || vm.gateOpen {
            HStack {
                if vm.supportsSort { SortMenu }
                if vm.gateOpen { RevealButton }
                Spacer()
                if vm.supportsRefine { RefinePill }
            }
        }
    }

    private var SortMenu: some View {
        Menu {
            Button {
                vm.selectSort(nil)
            } label: {
                if vm.isDefaultSort {
                    Label(vm.defaultSortName, systemImage: "checkmark")
                } else {
                    Text(vm.defaultSortName)
                }
            }

            Divider()

            ForEach(vm.sortOptions) { option in
                Button {
                    vm.selectSort(option.id)
                } label: {
                    if vm.selectedSortID == option.id {
                        Label(option.name, systemImage: "checkmark")
                    } else {
                        Text(option.name)
                    }
                }
            }
        } label: {
            Label(vm.selectedSortName, systemImage: "arrow.up.arrow.down")
                .font(.subheadline.weight(.medium))
        }
        .menuStyle(.button)
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
    }

    private var RevealButton: some View {
        Button {
            vm.revealed.toggle()
        } label: {
            Label(
                vm.revealed ? "Blur" : "Reveal",
                systemImage: vm.revealed ? "eye.slash" : "eye"
            )
            .font(.subheadline.weight(.medium))
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
    }

    @ViewBuilder
    private var RefinePill: some View {
        let active = vm.activeFilterCount > 0

        let button = Button {
            onRefine()
        } label: {
            Label("Refine", systemImage: "slider.horizontal.3")
                .font(.subheadline.weight(active ? .semibold : .medium))
        }
        .buttonBorderShape(.capsule)

        Group {
            if active {
                button.buttonStyle(.glassProminent).tint(.brand)
            } else {
                button.buttonStyle(.glass)
            }
        }
        .overlay(alignment: .topTrailing) {
            if active {
                Circle()
                    .fill(.danger)
                    .frame(width: Layout.dot, height: Layout.dot)
                    .overlay {
                        Circle().strokeBorder(Color.background, lineWidth: Layout.dotBorder)
                    }
                    .offset(x: Layout.dotInset, y: -Layout.dotInset)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.2), value: active)
        .accessibilityLabel(active ? "Refine, filters applied" : "Refine")
    }
}
