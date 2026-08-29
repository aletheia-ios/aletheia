//
//  DetailsChapterFilters.swift
//  aletheia
//
//  Created by Angelo Carasig on 29/8/2026.
//

import SwiftUI

struct DetailsChapterFilters: View {
    @Binding var filter: ChapterFilter
    let numbering: ChapterNumbering
    let showAll: Bool
    var sources: [ChapterFilter.Option<String>] = []
    var scanlators: [ChapterFilter.Option<String>] = []
    var languages: [ChapterFilter.Option<LanguageCode>] = []
    var onNumbering: (ChapterNumbering) -> Void
    var onShowAll: (Bool) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    private enum Motion {
        static let settle: Animation = .snappy(duration: 0.28)
    }

    private enum Layout {
        static let tintOpacity: Double = 0.3
        static let artwork: CGFloat = 16
    }

    private var subtitle: Text {
        if filter.isActive {
            Text("^[\(filter.count) filter](inflect: true) applied")
        } else {
            Text("Showing every chapter")
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: dimensions.spacing.space20) {
                    Numbering
                    Duplicates

                    Divider()
                        .padding(.vertical, dimensions.spacing.space4)

                    Progress
                    Downloads

                    if sources.count > 1 { Sources }
                    if scanlators.count > 1 { Scanlators }
                    if languages.count > 1 { Languages }
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.vertical, dimensions.spacing.space16)
            }
            .navigationTitle("Chapters")
            .navigationSubtitle(subtitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear") {
                        withAnimation(Motion.settle) { filter.clear() }
                    }
                    .disabled(!filter.isActive)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .animation(Motion.settle, value: filter)
    }
}

// MARK: - Series settings

extension DetailsChapterFilters {
    fileprivate var Numbering: some View {
        Section(
            "Numbering",
            note: "Sources often publish the same story whole and split. Pick which run to read."
        ) {
            ForEach(ChapterNumbering.allCases, id: \.self) { option in
                Chip(
                    option.label,
                    icon: option.icon,
                    selected: numbering == option,
                    enabled: !showAll
                ) {
                    onNumbering(option)
                }
            }
        }
        .opacity(showAll ? Layout.tintOpacity + 0.2 : 1)
    }

    fileprivate var Duplicates: some View {
        Section(
            "Duplicates",
            note: showAll
                ? "Every source's copy of a chapter is its own row, so numbering has nothing to pick between."
                : "Only the best source for each chapter number is shown."
        ) {
            Chip(
                "Show Every Source",
                icon: "square.on.square",
                selected: showAll,
                enabled: true
            ) {
                onShowAll(!showAll)
            }
        }
    }
}

// MARK: - Session filters

extension DetailsChapterFilters {
    fileprivate var Progress: some View {
        Section("Progress", note: nil) {
            ForEach(ChapterReadState.allCases, id: \.self) { state in
                Chip(
                    state.label,
                    icon: nil,
                    selected: filter.readStates.contains(state),
                    enabled: true
                ) {
                    filter.readStates.toggle(state)
                }
            }
        }
    }

    fileprivate var Downloads: some View {
        Section("Downloads", note: nil) {
            ForEach(ChapterDownloadState.allCases, id: \.self) { state in
                Chip(
                    state.label,
                    icon: nil,
                    selected: filter.downloads.contains(state),
                    enabled: true
                ) {
                    filter.downloads.toggle(state)
                }
            }
        }
    }
}

// MARK: - Provenance

extension DetailsChapterFilters {
    fileprivate var Sources: some View {
        Section("Sources", note: nil) {
            ForEach(sources) { option in
                Chip(
                    "\(option.name)  \(option.count)",
                    icon: nil,
                    artwork: option.artwork,
                    selected: filter.sources.contains(option.id),
                    enabled: true
                ) {
                    filter.sources.toggle(option.id)
                }
            }
        }
    }

    fileprivate var Scanlators: some View {
        Section("Scanlators", note: nil) {
            ForEach(scanlators) { option in
                Chip(
                    "\(option.name)  \(option.count)",
                    icon: nil,
                    artwork: nil,
                    selected: filter.scanlators.contains(option.id),
                    enabled: true
                ) {
                    filter.scanlators.toggle(option.id)
                }
            }
        }
    }

    fileprivate var Languages: some View {
        Section("Languages", note: nil) {
            ForEach(languages) { option in
                Chip(
                    "\(option.name)  \(option.count)",
                    icon: nil,
                    artwork: nil,
                    selected: filter.languages.contains(option.id),
                    enabled: true
                ) {
                    filter.languages.toggle(option.id)
                }
            }
        }
    }
}

// MARK: - Pieces

extension DetailsChapterFilters {
    fileprivate func Section<Content: View>(
        _ title: String,
        note: String?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.semibold)

            FlowLayout(spacing: dimensions.spacing.space8) {
                content()
            }

            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    fileprivate func Chip(
        _ title: String,
        icon: String?,
        artwork: ImageResource? = nil,
        selected: Bool,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            if let artwork {
                Image(artwork)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Layout.artwork, height: Layout.artwork)
                    .clipShape(.rect(cornerRadius: dimensions.radius.radius4))
            } else if let icon {
                Image(systemName: icon)
                    .font(.caption)
            }

            Text(title)
                .font(.subheadline)
                .fontWeight(selected ? .semibold : .regular)
        }
        .foregroundStyle(selected ? Palette.brandText : .textPrimary)
        .padding(.horizontal, dimensions.spacing.space12)
        .frame(height: dimensions.touchTarget)
        .glassEffect(
            selected
                ? .regular.tint(Palette.brand.opacity(Layout.tintOpacity)).interactive()
                : .regular.interactive(),
            in: .capsule
        )
        .contentShape(.capsule)
        .tappable(action: action)
        .disabled(!enabled)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

#Preview("Filters") {
    @Previewable @State var filter = ChapterFilter()

    Color.clear.sheet(isPresented: .constant(true)) {
        DetailsChapterFilters(
            filter: $filter,
            numbering: .all,
            showAll: false,
            onNumbering: { _ in },
            onShowAll: { _ in }
        )
    }
}

#Preview("Show All on") {
    @Previewable @State var filter = ChapterFilter(
        readStates: [.unread], downloads: [.downloaded])

    Color.clear.sheet(isPresented: .constant(true)) {
        DetailsChapterFilters(
            filter: $filter,
            numbering: .split,
            showAll: true,
            onNumbering: { _ in },
            onShowAll: { _ in }
        )
    }
}
