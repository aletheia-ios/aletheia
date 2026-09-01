//
//  DetailsChapterFilters.swift
//  aletheia
//
//  Created by Angelo Carasig on 29/8/2026.
//

import SwiftUI

struct DetailsChapterFilters: View {
    @Binding var filter: ChapterFilter
    let total: Int
    let matching: (ChapterFilter) -> Int
    var sources: [ChapterFilter.Option<String>] = []
    var scanlators: [ChapterFilter.Option<String>] = []
    var languages: [ChapterFilter.Option<LanguageCode>] = []

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var working: ChapterFilter

    init(
        filter: Binding<ChapterFilter>,
        total: Int,
        matching: @escaping (ChapterFilter) -> Int,
        sources: [ChapterFilter.Option<String>] = [],
        scanlators: [ChapterFilter.Option<String>] = [],
        languages: [ChapterFilter.Option<LanguageCode>] = []
    ) {
        _filter = filter
        self.total = total
        self.matching = matching
        self.sources = sources
        self.scanlators = scanlators
        self.languages = languages
        _working = State(initialValue: filter.wrappedValue)
    }

    private enum Motion {
        static let settle: Animation = .snappy(duration: 0.14)
    }

    private enum Layout {
        static let artwork: CGFloat = 22
    }

    private var subtitle: Text {
        if working.isActive {
            Text("Showing \(matching(working)) of ^[\(total) chapter](inflect: true)")
        } else {
            Text("Showing all ^[\(total) chapter](inflect: true)")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Progress
                Downloads

                if sources.count > 1 { Sources }
                if scanlators.count > 1 { Scanlators }
                if languages.count > 1 { Languages }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Filters")
            .navigationSubtitle(subtitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Apply") {
                        filter = working
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(working == filter)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .animation(Motion.settle, value: working)
        .sensoryFeedback(.selection, trigger: working.count)
    }
}

extension DetailsChapterFilters {
    fileprivate var Progress: some View {
        Section {
            ForEach(ChapterReadState.allCases, id: \.self) { state in
                SelectRow(state.label, selected: working.readStates.contains(state)) {
                    working.readStates.toggle(state)
                }
            }
        } header: {
            Text("Progress")
        } footer: {
            Text("Picking nothing in a group is the same as picking everything in it.")
        }
    }

    fileprivate var Downloads: some View {
        Section("Downloads") {
            ForEach(ChapterDownloadState.allCases, id: \.self) { state in
                SelectRow(state.label, selected: working.downloads.contains(state)) {
                    working.downloads.toggle(state)
                }
            }
        }
    }

    fileprivate var Sources: some View {
        Section("Sources") {
            ForEach(sources) { option in
                SelectRow(
                    option.name,
                    artwork: option.artwork,
                    count: option.count,
                    selected: working.sources.contains(option.id)
                ) {
                    working.sources.toggle(option.id)
                }
            }
        }
    }

    fileprivate var Scanlators: some View {
        Section("Scanlators") {
            ForEach(scanlators) { option in
                SelectRow(
                    option.name,
                    count: option.count,
                    selected: working.scanlators.contains(option.id)
                ) {
                    working.scanlators.toggle(option.id)
                }
            }
        }
    }

    fileprivate var Languages: some View {
        Section("Languages") {
            ForEach(languages) { option in
                SelectRow(
                    option.name,
                    count: option.count,
                    selected: working.languages.contains(option.id)
                ) {
                    working.languages.toggle(option.id)
                }
            }
        }
    }
}

extension DetailsChapterFilters {
    fileprivate func SelectRow(
        _ title: String,
        artwork: ImageResource? = nil,
        count: Int? = nil,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: dimensions.spacing.space12) {
                if let artwork {
                    Image(artwork)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Layout.artwork, height: Layout.artwork)
                        .clipShape(.rect(cornerRadius: dimensions.radius.radius4))
                }

                Text(title)
                    .foregroundStyle(.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: dimensions.spacing.space8)

                if let count {
                    Text("\(count)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(.brand)
                    .opacity(selected ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

#Preview("No filters") {
    @Previewable @State var filter = ChapterFilter()

    Color.clear.sheet(isPresented: .constant(true)) {
        DetailsChapterFilters(filter: $filter, total: 310, matching: { _ in 310 })
    }
}

#Preview("Filtered") {
    @Previewable @State var filter = ChapterFilter(
        readStates: [.unread], downloads: [.downloaded])

    Color.clear.sheet(isPresented: .constant(true)) {
        DetailsChapterFilters(
            filter: $filter,
            total: 310,
            matching: { _ in 42 },
            sources: [
                .init(id: "mangadex", name: "MangaDex", artwork: nil, count: 42),
                .init(id: "comick", name: "Comick", artwork: nil, count: 18),
            ],
            scanlators: [
                .init(id: "Asura", name: "Asura Scans", artwork: nil, count: 30),
                .init(id: "Flame", name: "Flame Scans", artwork: nil, count: 30),
            ]
        )
    }
}
