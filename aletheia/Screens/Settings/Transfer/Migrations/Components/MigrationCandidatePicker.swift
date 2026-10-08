//
//  MigrationCandidatePicker.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct MigrationCandidatePicker: View {
    let title: String
    let candidates: [MigrationCandidate]
    let selected: MigrationCandidate?
    let sourcesBySlug: [String: Source]
    let searching: Bool
    let failure: String?
    let onSearch: (String) -> Void
    let onSelect: (MigrationCandidate) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dimensions) private var dimensions

    @State private var query: String

    init(
        title: String,
        candidates: [MigrationCandidate],
        selected: MigrationCandidate?,
        sourcesBySlug: [String: Source],
        searching: Bool,
        failure: String?,
        onSearch: @escaping (String) -> Void,
        onSelect: @escaping (MigrationCandidate) -> Void
    ) {
        self.title = title
        self.candidates = candidates
        self.selected = selected
        self.sourcesBySlug = sourcesBySlug
        self.searching = searching
        self.failure = failure
        self.onSearch = onSearch
        self.onSelect = onSelect
        _query = State(initialValue: title)
    }

    @State private var filter: String?

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 12)]
    private enum Layout {
        static let skeletonCount = 6
        static let sourceIconSize: CGFloat = 20
        static let tileSize: CGFloat = 44
        static let tileIconSize: CGFloat = 20
        static let tint: Double = 0.25
        static let fill: Double = 0.1
        static let swap: Animation = .spring(response: 0.35, dampingFraction: 0.8)
    }

    private var phase: LoadPhase {
        if searching {
            .pending
        } else if failure != nil {
            .failed
        } else if candidates.isEmpty {
            .empty
        } else {
            .content
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: dimensions.spacing.space12) {
                    if phase == .content, candidates.count > 1 {
                        Filters
                            .padding(.horizontal, dimensions.screenMargin)
                            .transition(.opacity)
                    }

                    switch phase {
                    case .pending:
                        Skeleton
                            .transition(.opacity)

                    case .empty:
                        ContentUnavailableView {
                            Label("No Matches", systemImage: "magnifyingglass")
                        } description: {
                            Text("Try a different title for \(title).")
                        }
                        .transition(.opacity)

                    case .content:
                        Content
                            .transition(.opacity)

                    case .failed:
                        ContentUnavailableView {
                            Label("Couldn't Search", systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(failure ?? "")
                        } actions: {
                            Button("Try Again") { onSearch(query) }
                        }
                        .transition(.opacity)
                    }
                }
                .padding(.top, dimensions.spacing.space8)
                .animation(.settle, value: phase)
            }
            .searchable(
                text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: title)
            .onSubmit(of: .search) { onSearch(query) }
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .navigationTitle("Choose a Match")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark", action: dismiss.callAsFunction)
                        .labelStyle(.iconOnly)
                }
            }
        }
        .presentationDetents([.large])
    }

    private var Content: some View {
        let shown = filter.map { slug in candidates.filter { $0.sourceSlug == slug } } ?? candidates

        return LazyVGrid(columns: columns, spacing: dimensions.spacing.space12) {
            ForEach(shown) { candidate in
                CandidateCard(candidate)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, dimensions.screenMargin)
        .padding(.bottom, dimensions.screenMargin)
        .animation(Layout.swap, value: filter)
        .animation(Layout.swap, value: selected)
    }

    private var Filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: dimensions.spacing.space8) {
                FilterTile(slug: nil, count: candidates.count)

                ForEach(MigrationCandidate.grouped(candidates)) { group in
                    FilterTile(slug: group.slug, count: group.candidates.count)
                }
            }
        }
    }

    private func FilterTile(slug: String?, count: Int) -> some View {
        let active = filter == slug

        return VStack(spacing: dimensions.spacing.space2) {
            if let slug, let icon = sourcesBySlug[slug]?.descriptor.icon {
                SourceIcon(icon, size: Layout.tileIconSize)
            } else {
                Text(slug == nil ? "All" : "?")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .frame(height: Layout.tileIconSize)
            }

            Text("\(count)")
                .font(.caption2)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(active ? AnyShapeStyle(Palette.brandText) : AnyShapeStyle(.secondary))
        }
        .frame(width: Layout.tileSize, height: Layout.tileSize)
        .background(
            active ? Palette.brand.opacity(Layout.tint) : .clear,
            in: .rect(cornerRadius: dimensions.radius.radius8)
        )
        .background(
            .primary.opacity(Layout.fill),
            in: .rect(cornerRadius: dimensions.radius.radius8)
        )
        .contentShape(.rect)
        .tappable { filter = slug }
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var Skeleton: some View {
        LazyVGrid(columns: columns, spacing: dimensions.spacing.space12) {
            ForEach(0..<Layout.skeletonCount, id: \.self) { _ in
                SourceCard()
            }
        }
        .padding(.horizontal, dimensions.screenMargin)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func CandidateCard(_ candidate: MigrationCandidate) -> some View {
        let source = sourcesBySlug[candidate.sourceSlug]

        return SourceCard(
            stub: candidate.stub, source: source,
            selected: candidate == selected
        )
        .animation(.settle, value: candidate == selected)
        .overlay(alignment: .topLeading) { Icon(source) }
        .contentShape(.rect)
        .tappable {
            onSelect(candidate)
            dismiss()
        }
    }

    @ViewBuilder
    private func Icon(_ source: Source?) -> some View {
        if let icon = source?.descriptor.icon {
            SourceIcon(icon, size: Layout.sourceIconSize)
                .padding(dimensions.spacing.space4)
        }
    }
}
