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
        static let settle: Animation = .snappy(duration: 0.14)
    }

    private enum Layout {
        static let artwork: CGFloat = 22
    }

    private var subtitle: Text {
        if filter.isActive {
            Text("^[\(filter.count) filter](inflect: true) applied")
        } else {
            Text("No filters applied")
        }
    }

    private var feedbackTrigger: Int {
        filter.count
    }

    var body: some View {
        NavigationStack {
            Form {
                Numbering
                Duplicates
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
                    Button("Clear") {
                        withAnimation(Motion.settle) { filter.clear() }
                    }
                    .tint(Palette.danger)
                    .disabled(!filter.isActive)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .animation(Motion.settle, value: filter)
        .sensoryFeedback(.selection, trigger: feedbackTrigger)
        .sensoryFeedback(.selection, trigger: numbering)
        .sensoryFeedback(.selection, trigger: showAll)
    }
}

extension DetailsChapterFilters {
    fileprivate var Numbering: some View {
        Section {
            Picker(
                "Numbering",
                selection: Binding(get: { numbering }, set: onNumbering)
            ) {
                ForEach(ChapterNumbering.allCases, id: \.self) { option in
                    Label(option.label, systemImage: option.icon)
                        .tag(option)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .disabled(showAll)
        } header: {
            Text("Numbering")
        } footer: {
            Text(
                showAll
                    ? "Turn off Show Every Source to pick a numbering track."
                    : "Sources often publish the same story whole and split. Pick which run to read."
            )
        }
    }

    fileprivate var Duplicates: some View {
        Section {
            Toggle(
                "Show Every Source",
                isOn: Binding(get: { showAll }, set: onShowAll)
            )
        } footer: {
            Text(
                showAll
                    ? "Every source's copy of a chapter is its own row."
                    : "Only the best source for each chapter number is shown."
            )
        }
    }

    fileprivate var Progress: some View {
        Section("Progress") {
            ForEach(ChapterReadState.allCases, id: \.self) { state in
                SelectRow(state.label, selected: filter.readStates.contains(state)) {
                    filter.readStates.toggle(state)
                }
            }
        }
    }

    fileprivate var Downloads: some View {
        Section {
            ForEach(ChapterDownloadState.allCases, id: \.self) { state in
                SelectRow(state.label, selected: filter.downloads.contains(state)) {
                    filter.downloads.toggle(state)
                }
            }
        } header: {
            Text("Downloads")
        } footer: {
            Text("Picking nothing in a group is the same as picking everything in it.")
        }
    }
}

extension DetailsChapterFilters {
    fileprivate var Sources: some View {
        Section("Sources") {
            ForEach(sources) { option in
                SelectRow(
                    option.name,
                    artwork: option.artwork,
                    count: option.count,
                    selected: filter.sources.contains(option.id)
                ) {
                    filter.sources.toggle(option.id)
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
                    selected: filter.scanlators.contains(option.id)
                ) {
                    filter.scanlators.toggle(option.id)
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
                    selected: filter.languages.contains(option.id)
                ) {
                    filter.languages.toggle(option.id)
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
            sources: [
                .init(id: "mangadex", name: "MangaDex", artwork: nil, count: 42),
                .init(id: "comick", name: "Comick", artwork: nil, count: 18),
            ],
            scanlators: [
                .init(id: "Asura", name: "Asura Scans", artwork: nil, count: 30),
                .init(id: "Flame", name: "Flame Scans", artwork: nil, count: 30),
            ],
            onNumbering: { _ in },
            onShowAll: { _ in }
        )
    }
}
