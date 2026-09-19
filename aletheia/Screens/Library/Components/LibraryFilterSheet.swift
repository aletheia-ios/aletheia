//
//  LibraryFilterSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import SwiftUI
import Tagged

struct LibraryFilterSheet: View {
    @Binding var filter: LibraryFilter
    var tags: [LibraryViewModel.Option<TagRecord.ID>] = []
    var authors: [LibraryViewModel.Option<AuthorRecord.ID>] = []
    var sources: [LibraryViewModel.Option<SourceRecord.ID>] = []
    var trackers: [LibraryViewModel.Option<TrackerFilter>] = []
    var matching: Int
    var total: Int

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dimensions) private var dimensions

    private enum Threshold {
        static let searchable = 15
        static let shown = 60
    }

    private enum Layout {
        static let artwork: CGFloat = 22
        static let restFill = 0.06
        static let tintFill = 0.14
        static let quickColumns = 2
        static let cellRadius: CGFloat = 26
    }

    @State private var detent: PresentationDetent = .large
    @State private var query = ""
    @State private var searches: [Category: String] = [:]

    var body: some View {
        NavigationStack {
            Overview
                .navigationDestination(for: Category.self) { Editor($0) }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .sensoryFeedback(.selection, trigger: filter)
    }

    private var menu: LibraryFilterMenu {
        LibraryFilterMenu(filter: filter, tags: tags, authors: authors, sources: sources, trackers: trackers)
    }

    private var Overview: some View {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = menu.hits(for: text, limit: Threshold.shown)

        return List {
            Section {
                SearchRow($query, prompt: String(localized: "Find a filter"))
            }

            if text.isEmpty {
                let active = menu.active
                if !active.isEmpty {
                    Section { ActiveChips(active) }
                }

                ForEach(Category.quick, id: \.self) { category in
                    Section {
                        QuickChoices(category)
                    } header: {
                        Header(category.title)
                    }
                }

                Section {
                    ForEach(menu.refinements, id: \.self) { CategoryRow($0) }
                } header: {
                    Header(String(localized: "Refine further"))
                }
            } else {
                ForEach(results.hits, id: \.category) { hit in
                    Section {
                        if hit.categoryMatches {
                            CategoryRow(hit.category)
                        }
                        ForEach(hit.matches) { OptionRow($0, in: hit.category) }
                    } header: {
                        Header(hit.category.title)
                    }
                }

                if results.omitted > 0 {
                    Section {
                    } footer: {
                        Text("^[\(results.omitted) more match](inflect: true) not shown.")
                    }
                }

                if results.hits.isEmpty {
                    Section { ContentUnavailableView.search(text: text) }
                        .listRowBackground(Color.clear)
                }
            }
        }
        .listSectionSpacing(.compact)
        .navigationTitle("Filters")
        .navigationSubtitle(Count)
        .toolbarTitleDisplayMode(.large)
        .toolbar {
            if filter.isActive {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear All", role: .destructive) { withAnimation { filter.clear() } }
                        .tint(Palette.danger)
                }
            }
            Close
        }
    }

    private func Editor(_ category: Category) -> some View {
        let all = menu.choices(for: category)
        let query = Binding(get: { searches[category] ?? "" }, set: { searches[category] = $0 })

        return Options(
            category, all: all, searchable: category.searchFirst || all.count > Threshold.searchable, query: query
        )
        .listSectionSpacing(.compact)
        .navigationTitle(category.title)
        .navigationSubtitle(Count)
        .toolbarTitleDisplayMode(.large)
        .toolbar { Close }
    }

    private func Options(_ category: Category, all: [Choice], searchable: Bool, query: Binding<String>) -> some View {
        let text = query.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let selected = filter.count(for: category)
        let chosen = all.filter { $0.state != .off }
        let rest = all.filter {
            $0.state == .off && (text.isEmpty || $0.label.localizedCaseInsensitiveContains(text))
        }
        let prompting = category.searchFirst && text.isEmpty

        return List {
            if searchable {
                Section {
                    SearchRow(
                        query,
                        prompt: String(localized: "Search \(all.count) \(category.title.lowercased())")
                    )
                }
            }

            if !searchable {
                Section {
                    ForEach(all) { OptionRow($0, in: category) }
                } footer: {
                    if let note = category.note { Text(note) }
                }
            } else {
                if selected > 0 {
                    Section {
                        ForEach(chosen) { OptionRow($0, in: category) }
                    } header: {
                        Header(String(localized: "Selected"))
                    } footer: {
                        if selected > chosen.count {
                            Text("^[\(selected - chosen.count) selected option](inflect: true) no longer in library")
                        } else if let note = category.note {
                            Text(note)
                        }
                    }
                }

                if !prompting, !rest.isEmpty {
                    Section {
                        ForEach(rest.prefix(Threshold.shown)) { OptionRow($0, in: category) }
                    } header: {
                        Header(text.isEmpty ? String(localized: "All") : String(localized: "Results"))
                    } footer: {
                        if rest.count > Threshold.shown {
                            Text("Showing \(Threshold.shown) of \(rest.count), type to narrow")
                        }
                    }
                } else if prompting, selected == 0 {
                    Section {
                        ContentUnavailableView(
                            "Search \(all.count) \(category.title)",
                            systemImage: "magnifyingglass",
                            description: Text("Search for an option to include or exclude.")
                        )
                    }
                    .listRowBackground(Color.clear)
                } else if !text.isEmpty {
                    Section { ContentUnavailableView.search(text: text) }
                        .listRowBackground(Color.clear)
                }
            }

            if selected > 0 {
                Section {
                    Button("Reset", role: .destructive) { withAnimation { filter.clear(category) } }
                }
            }
        }
    }

    private func SearchRow(_ text: Binding<String>, prompt: String) -> some View {
        Searchbar(searchText: text, placeholder: prompt, style: .inline)
            .listRowInsets(
                EdgeInsets(top: 0, leading: dimensions.spacing.space12, bottom: 0, trailing: dimensions.spacing.space12))
    }

    private var Count: Text {
        matching == total
            ? Text("^[\(total) series](inflect: true)")
            : Text("\(matching) of ^[\(total) series](inflect: true)")
    }

    private var Close: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(role: .close) { dismiss() }
        }
    }
}

extension LibraryFilterSheet {
    fileprivate func CategoryRow(_ category: Category) -> some View {
        NavigationLink(value: category) {
            Label {
                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text(category.title)
                    if filter.count(for: category) > 0 {
                        Summary(category)
                            .font(.footnote)
                            .lineLimit(2)
                    }
                }
            } icon: {
                Image(systemName: category.icon)
                    .foregroundStyle(.primary)
            }
        }
    }

    fileprivate func Summary(_ category: Category) -> Text {
        let chosen = menu.choices(for: category).filter { $0.state != .off }
        let count = filter.count(for: category)

        guard count == chosen.count else {
            return Text("\(count) selected").foregroundStyle(.secondary)
        }

        return chosen.enumerated().reduce(Text(verbatim: "")) { text, item in
            let (index, choice) = item
            let part = Text("\(Image(systemName: choice.state.glyph ?? "")) \(choice.title)")
                .foregroundStyle(choice.state.tint ?? Color.secondary)
            return index == 0 ? part : Text("\(text)   \(part)")
        }
    }

    private func Header(_ title: String) -> some View {
        Text(title)
            .font(.title3.bold())
            .foregroundStyle(Color.primary)
            .textCase(nil)
    }

    fileprivate func ActiveChips(_ active: [Choice]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: dimensions.spacing.space8) {
                ForEach(active) { choice in
                    let tint = choice.state.tint ?? Color.primary

                    HStack(spacing: dimensions.spacing.space4) {
                        if let glyph = choice.state.glyph {
                            Image(systemName: glyph)
                                .font(.caption2.weight(.bold))
                        }
                        if let artwork = choice.artwork {
                            SourceIcon(artwork, size: dimensions.size.icon16)
                        }
                        Text(choice.title)
                        Image(systemName: "xmark")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.leading, dimensions.spacing.space2)
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(tint)
                    .padding(.horizontal, dimensions.spacing.space12)
                    .padding(.vertical, dimensions.spacing.space8)
                    .background(tint.opacity(Layout.tintFill), in: .capsule)
                    .contentShape(.capsule)
                    .tappable { withAnimation { choice.apply(&filter, .off) } }
                    .accessibilityHint("Removes this filter")
                }
            }
        }
        .scrollClipDisabled()
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    @ViewBuilder
    fileprivate func QuickChoices(_ category: Category) -> some View {
        let options = menu.choices(for: category)
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: dimensions.spacing.space8),
            count: min(options.count, Layout.quickColumns)
        )

        return LazyVGrid(columns: columns, spacing: dimensions.spacing.space8) {
            ForEach(options) { choice in
                Menu {
                    StatePicker(choice) { Text(choice.label) }
                } label: {
                    QuickChip(choice, icon: choice.icon ?? category.icon)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel(choice.label)
                .accessibilityValue(Text(choice.state.name))
            }
        }
        .listRowInsets(EdgeInsets(
            top: dimensions.spacing.space4,
            leading: 0,
            bottom: dimensions.spacing.space4,
            trailing: 0
        ))
        .listRowBackground(Color.clear)
    }

    private func QuickChip(_ choice: Choice, icon: String) -> some View {
        let tint = choice.state.tint

        return HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: icon)
                .frame(width: dimensions.size.icon20)
            Text(choice.title)
            if let glyph = choice.state.glyph {
                Image(systemName: glyph)
                    .font(.footnote.weight(.bold))
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tint ?? Color.secondary)
        }
        .font(.subheadline)
        .fontWeight(tint == nil ? .regular : .medium)
        .foregroundStyle(tint ?? Color.primary)
        .padding(.horizontal, dimensions.spacing.space12)
        .frame(minHeight: dimensions.size.controlL)
        .background(
            (tint ?? Color.primary).opacity(tint == nil ? Layout.restFill : Layout.tintFill),
            in: .rect(cornerRadius: Layout.cellRadius)
        )
        .contentShape(.rect(cornerRadius: Layout.cellRadius))
    }

    fileprivate func OptionRow(_ choice: Choice, in category: Category) -> some View {
        let tint = choice.state.tint

        return Menu {
            StatePicker(choice) { Text(choice.label) }
        } label: {
            HStack(spacing: dimensions.spacing.space12) {
                ChoiceIcon(choice)
                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text(choice.title)
                        .foregroundStyle(tint ?? Color.primary)
                    if let detail = choice.detail {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if let glyph = choice.state.glyph {
                    Image(systemName: glyph)
                        .fontWeight(.semibold)
                        .foregroundStyle(tint ?? Color.primary)
                }
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel(choice.label)
        .accessibilityValue(Text(choice.state.name))
    }

    private func StatePicker(_ choice: Choice, @ViewBuilder label: () -> some View) -> some View {
        Picker(
            selection: Binding(
                get: { choice.state },
                set: { state in withAnimation { choice.apply(&filter, state) } }
            )
        ) {
            ForEach([TriState.off, .included, .excluded], id: \.self) { Text($0.name).tag($0) }
        } label: {
            label()
        }
    }

    @ViewBuilder
    private func ChoiceIcon(_ choice: Choice) -> some View {
        if let artwork = choice.artwork {
            SourceIcon(artwork, size: Layout.artwork)
        } else if let icon = choice.icon {
            Image(systemName: icon)
                .foregroundStyle(choice.state.tint ?? Color.primary)
                .frame(width: dimensions.size.icon24)
        }
    }

}

extension LibraryFilterSheet {
    typealias Category = LibraryFilterMenu.Category
    typealias Choice = LibraryFilterMenu.Choice
}

extension TriState {
    fileprivate var name: LocalizedStringKey {
        switch self {
        case .off: "Any"
        case .included: "Include"
        case .excluded: "Exclude"
        }
    }

    fileprivate var tint: Color? {
        switch self {
        case .off: nil
        case .included: .success
        case .excluded: .danger
        }
    }

    fileprivate var glyph: String? {
        switch self {
        case .off: nil
        case .included: "checkmark"
        case .excluded: "minus.circle"
        }
    }
}
