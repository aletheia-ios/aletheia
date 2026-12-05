//
//  LibraryFilterSheet.swift
//  Aletheia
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
    var collections: [LibraryViewModel.Option<CollectionRecord.ID>] = []
    var scanlators: [LibraryViewModel.Option<ScanlatorRecord.ID>] = []
    var languages: [LibraryViewModel.Option<LanguageCode>] = []
    var tally = LibraryViewModel.Tally()
    var matching: Int
    var total: Int
    var isSaving = false
    var onSave: (CollectionForm.Draft, Rule) -> Void = { _, _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dimensions) private var dimensions

    private enum Threshold {
        static let featured = 12
        static let searchable = 15
        static let shown = 60
    }

    private enum Layout {
        static let artwork: CGFloat = 18
        static let chipHeight: CGFloat = 36
        static let headerHeight: CGFloat = 28
        static let tabHeight: CGFloat = 32
        static let tabFill = 0.14
        static let badgeOffset = CGSize(width: 14, height: -10)
        static let restFill = 0.06
        static let tintFill = 0.14
        static let tintStroke = 0.35
        static let tintCount = 0.7
    }

    private enum Motion {
        static let tap: Animation = .snappy(duration: 0.18)
        static let swap: Animation = .snappy(duration: 0.22)
    }

    @State private var group = Group.reading
    @State private var detent: PresentationDetent = .large
    @State private var query = ""
    @State private var searches: [Category: String] = [:]
    @State private var naming = false
    @Namespace private var tabs

    var body: some View {
        NavigationStack {
            Overview
                .navigationDestination(for: Category.self) { AllOptions($0) }
                .navigationDestination(isPresented: $naming) {
                    CollectionForm(isSaving: isSaving, smartFilters: Summary(menu.active)) {
                        draft in
                        guard let rule = menu.rule else { return }
                        onSave(draft, rule)
                    }
                }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .sensoryFeedback(.selection, trigger: filter)
    }

    private func Save(_ menu: LibraryFilterMenu) -> some View {
        let rule = menu.rule

        return VStack(spacing: dimensions.spacing.space8) {
            Button {
                naming = true
            } label: {
                Label("Save as Smart Collection", systemImage: "rectangle.stack.badge.plus")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity, minHeight: dimensions.size.control)
            }
            .buttonStyle(.glassProminent)
            .disabled(rule == nil || isSaving)

            SwiftUI.Group {
                if rule == nil {
                    Text("Disconnected can't be saved to a smart collection.")
                } else {
                    Text("^[\(matching) series](inflect: true) match today")
                        .contentTransition(.numericText(value: Double(matching)))
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .animation(Motion.tap, value: matching)
        }
        .padding(.horizontal, dimensions.screenMargin)
        .padding(.vertical, dimensions.spacing.space8)
    }

    private func Summary(_ active: [Choice]) -> Text {
        let parts = active.map { choice in
            Text("\(Image(systemName: choice.state.glyph ?? "")) \(choice.label)")
                .foregroundStyle(choice.state.tint(choice.tint) ?? .primary)
                .strikethrough(choice.state == .excluded)
        }
        let joined = parts.dropFirst().reduce(parts.first ?? Text(verbatim: "")) {
            Text("\($0)   \($1)")
        }

        guard filter.matchAllTags, filter.tags.included.count > 1 else { return joined }
        return Text("\(joined)   \(Text("All tags must match").foregroundStyle(.secondary))")
    }

    private var menu: LibraryFilterMenu {
        LibraryFilterMenu(
            filter: filter, tags: tags, authors: authors, sources: sources, trackers: trackers,
            collections: collections, scanlators: scanlators, languages: languages, tally: tally)
    }

    private var Overview: some View {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let menu = menu
        let active = menu.active

        return ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space32) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                    Searchbar(searchText: $query, placeholder: String(localized: "Find a filter"))

                    if text.isEmpty {
                        Tabs(menu)
                    }

                    ZStack(alignment: .leading) {
                        if active.isEmpty {
                            Text("Tap once to include, twice to exclude.")
                                .font(.footnote)
                                .foregroundStyle(.tertiary)
                                .transition(.opacity)
                        } else {
                            ActiveChips(active)
                                .transition(.opacity)
                        }
                    }
                    .frame(height: Layout.chipHeight)
                }

                if text.isEmpty {
                    ForEach(menu.categories(in: group), id: \.self) { category in
                        let featured = menu.featured(for: category, limit: Threshold.featured)
                        CategorySection(category, choices: featured.choices, total: featured.total)
                    }
                    .id(group)
                    .transition(.opacity)
                } else {
                    Results(menu, text: text)
                }

            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.spacing.space32)
            .animation(Motion.tap, value: active.isEmpty)
            .animation(Motion.swap, value: group)
        }
        .scrollDismissesKeyboard(.immediately)
        .scrollEdgeEffectStyle(.soft, for: .all)
        .safeAreaBar(edge: .bottom) {
            if !active.isEmpty {
                Save(menu)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.swap, value: active.isEmpty)
        .navigationTitle("Filters")
        .navigationSubtitle(Count)
        .toolbarTitleDisplayMode(.large)
        .toolbar {
            if filter.isActive {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear All", role: .destructive) {
                        withAnimation(Motion.tap) { filter.clear() }
                    }
                    .tint(Palette.danger)
                }
            }
            Close
        }
    }

    private func Tabs(_ menu: LibraryFilterMenu) -> some View {
        HStack(spacing: 0) {
            ForEach(Group.allCases, id: \.self) { tab in
                let count = filter.count(for: tab)
                let selected = tab == group

                Text(tab.title)
                    .font(.subheadline)
                    .fontWeight(selected ? .semibold : .regular)
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                    .overlay(alignment: .topTrailing) {
                        if count > 0 {
                            Text("\(count)")
                                .font(.caption2)
                                .fontWeight(.bold)
                                .monospacedDigit()
                                .contentTransition(.numericText(value: Double(count)))
                                .foregroundStyle(.onBrand)
                                .padding(
                                    .horizontal,
                                    dimensions.spacing.space4 + dimensions.spacing.space2
                                )
                                .padding(.vertical, dimensions.spacing.space2)
                                .background(.danger, in: .capsule)
                                .fixedSize()
                                .offset(x: Layout.badgeOffset.width, y: Layout.badgeOffset.height)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .animation(Motion.tap, value: count)
                    .frame(maxWidth: .infinity, minHeight: Layout.tabHeight)
                    .background {
                        if selected {
                            Capsule()
                                .fill(Color.primary.opacity(Layout.tabFill))
                                .matchedGeometryEffect(id: "tab", in: tabs)
                        }
                    }
                    .contentShape(.capsule)
                    .tappable { withAnimation(Motion.swap) { group = tab } }
                    .accessibilityLabel(tab.title)
                    .accessibilityValue(
                        count > 0 ? Text("^[\(count) filter](inflect: true) set") : Text("")
                    )
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(dimensions.spacing.space4)
        .background(Color.primary.opacity(Layout.restFill), in: .capsule)
    }

    @ViewBuilder
    private func Results(_ menu: LibraryFilterMenu, text: String) -> some View {
        let results = menu.hits(for: text, limit: Threshold.shown)

        if results.hits.isEmpty {
            UnavailableView.search(text: text)
        } else {
            ForEach(results.hits, id: \.category) { hit in
                let choices =
                    hit.categoryMatches && hit.matches.isEmpty
                    ? menu.featured(for: hit.category, limit: Threshold.featured).choices
                    : hit.matches
                CategorySection(
                    hit.category, choices: choices, total: menu.choices(for: hit.category).count)
            }

            if results.omitted > 0 {
                Text("^[\(results.omitted) more match](inflect: true) not shown.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func CategorySection(_ category: Category, choices: [Choice], total: Int) -> some View {
        let selected = filter.count(for: category)

        return VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            HStack(spacing: dimensions.spacing.space12) {
                Text(category.title)
                    .font(.headline)

                Spacer(minLength: 0)

                if category == .tags, filter.tags.included.count > 1 {
                    Match
                        .transition(.opacity)
                }

                if selected > 0 {
                    Button("Clear", role: .destructive) {
                        withAnimation(Motion.tap) { filter.clear(category) }
                    }
                    .font(.subheadline)
                    .buttonStyle(.borderless)
                    .tint(Palette.danger)
                    .transition(.opacity)
                }
            }
            .frame(height: Layout.headerHeight)
            .animation(Motion.tap, value: selected > 0)

            FlowLayout(spacing: dimensions.spacing.space8) {
                ForEach(choices) { Chip($0) }
            }

            if category.isLarge, total > choices.count {
                NavigationLink(value: category) {
                    HStack(spacing: dimensions.spacing.space4) {
                        Text("Show All \(total)")
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.borderless)
                .tint(.brandText)
            }
        }
    }

    private var Match: some View {
        Button {
            withAnimation(Motion.tap) { filter.matchAllTags.toggle() }
        } label: {
            Label(
                filter.matchAllTags ? "Match All" : "Match Any",
                systemImage: filter.matchAllTags ? "circle.grid.2x2.fill" : "circle.grid.2x2"
            )
            .contentTransition(.symbolEffect(.replace))
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, dimensions.spacing.space8)
            .padding(.vertical, dimensions.spacing.space4)
            .background(Color.primary.opacity(Layout.restFill), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityHint(
            "Switches between series with any of these tags and series with all of them")
    }

    private func Chip(_ choice: Choice) -> some View {
        let tint = choice.state.tint(choice.tint)

        return HStack(spacing: dimensions.spacing.space4 + dimensions.spacing.space2) {
            if let artwork = choice.artwork {
                SourceIcon(artwork, size: Layout.artwork)
                    .overlay(alignment: .bottomTrailing) {
                        if let glyph = choice.state.glyph {
                            Image(systemName: glyph)
                                .font(.system(size: Layout.artwork / 2, weight: .bold))
                                .foregroundStyle(tint ?? .primary)
                                .background(Palette.canvas, in: .circle)
                                .offset(x: dimensions.spacing.space4, y: dimensions.spacing.space4)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
            } else if let icon = choice.icon {
                Image(systemName: choice.state.glyph ?? icon)
                    .contentTransition(.symbolEffect(.replace))
            }

            Text(choice.label)
                .strikethrough(choice.state == .excluded)

            if let count = choice.count {
                Text("\(count)")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(
                        tint.map { AnyShapeStyle($0.opacity(Layout.tintCount)) }
                            ?? AnyShapeStyle(.tertiary))
            }
        }
        .font(.subheadline)
        .foregroundStyle(tint ?? .primary)
        .padding(.horizontal, dimensions.spacing.space12)
        .frame(minHeight: Layout.chipHeight)
        .background {
            Capsule()
                .fill((tint ?? .primary).opacity(tint == nil ? Layout.restFill : Layout.tintFill))
            Capsule()
                .strokeBorder((tint ?? .clear).opacity(Layout.tintStroke))
        }
        .contentShape(.capsule)
        .animation(Motion.tap, value: choice.state)
        .tappable { withAnimation(Motion.tap) { choice.apply(&filter, choice.state.next) } }
        .contextMenu { StatePicker(choice) }
        .accessibilityLabel(choice.label)
        .accessibilityValue(Text(choice.state.name))
        .accessibilityHint("Cycles between include, exclude and any")
    }

    private func StatePicker(_ choice: Choice) -> some View {
        Picker(
            choice.label,
            selection: Binding(
                get: { choice.state },
                set: { state in withAnimation(Motion.tap) { choice.apply(&filter, state) } }
            )
        ) {
            ForEach([TriState.off, .included, .excluded], id: \.self) {
                Label($0.name, systemImage: $0.glyph ?? "circle").tag($0)
            }
        }
    }

    fileprivate func ActiveChips(_ active: [Choice]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: dimensions.spacing.space8) {
                ForEach(active) { choice in
                    let tint = choice.state.tint(choice.tint) ?? Color.primary

                    HStack(spacing: dimensions.spacing.space4) {
                        if let glyph = choice.state.glyph {
                            Image(systemName: glyph)
                                .font(.caption.weight(.bold))
                        }
                        if let artwork = choice.artwork {
                            SourceIcon(artwork, size: dimensions.size.icon16)
                        }
                        Text(choice.label)
                            .strikethrough(choice.state == .excluded)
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
                    .tappable { withAnimation(Motion.tap) { choice.apply(&filter, .off) } }
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .accessibilityHint("Removes this filter")
                }
            }
        }
        .scrollClipDisabled()
    }

    private func AllOptions(_ category: Category) -> some View {
        let all = menu.choices(for: category)
        let query = Binding(get: { searches[category] ?? "" }, set: { searches[category] = $0 })
        let text = query.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let rest = all.filter { text.isEmpty || $0.label.localizedCaseInsensitiveContains(text) }
            .sorted { ($0.count ?? 0) > ($1.count ?? 0) }

        return List {
            if all.count > Threshold.searchable {
                Section {
                    Searchbar(
                        searchText: query,
                        placeholder: String(
                            localized: "Search \(all.count) \(category.title.lowercased())"),
                        style: .inline
                    )
                    .listRowInsets(
                        EdgeInsets(
                            top: 0, leading: dimensions.spacing.space12, bottom: 0,
                            trailing: dimensions.spacing.space12))
                }
            }

            if !rest.isEmpty {
                Section {
                    ForEach(rest.prefix(Threshold.shown)) { Row($0) }
                } header: {
                    HStack {
                        Text(text.isEmpty ? "Most Common" : "Results")
                        Spacer()
                        if category == .tags, filter.tags.included.count > 1 { Match }
                    }
                } footer: {
                    if rest.count > Threshold.shown {
                        Text("Showing \(Threshold.shown) of \(rest.count), type to narrow")
                    }
                }
            } else if !text.isEmpty {
                Section { UnavailableView.search(text: text) }
                    .listRowBackground(Color.clear)
            }
        }
        .listSectionSpacing(.compact)
        .navigationTitle(category.title)
        .navigationSubtitle(Count)
        .toolbarTitleDisplayMode(.large)
        .toolbar {
            if filter.count(for: category) > 0 {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear", role: .destructive) {
                        withAnimation(Motion.tap) { filter.clear(category) }
                    }
                    .tint(Palette.danger)
                }
            }
            Close
        }
    }

    private func Row(_ choice: Choice) -> some View {
        let tint = choice.state.tint(choice.tint)

        return HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: choice.state.glyph ?? "circle")
                .font(.title3)
                .foregroundStyle(tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.tertiary))
                .contentTransition(.symbolEffect(.replace))

            if let artwork = choice.artwork {
                SourceIcon(artwork, size: dimensions.size.icon24)
            }

            Text(choice.label)
                .strikethrough(choice.state == .excluded)
                .foregroundStyle(tint ?? .primary)

            Spacer(minLength: 0)

            if let count = choice.count {
                Text("\(count)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(.rect)
        .animation(Motion.tap, value: choice.state)
        .tappable { withAnimation(Motion.tap) { choice.apply(&filter, choice.state.next) } }
        .contextMenu { StatePicker(choice) }
        .accessibilityLabel(choice.label)
        .accessibilityValue(Text(choice.state.name))
        .accessibilityHint("Cycles between include, exclude and any")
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
    typealias Category = LibraryFilterMenu.Category
    typealias Choice = LibraryFilterMenu.Choice
    typealias Group = LibraryFilterMenu.Group
}

extension TriState {
    fileprivate var name: LocalizedStringKey {
        switch self {
        case .off: "Any"
        case .included: "Include"
        case .excluded: "Exclude"
        }
    }

    fileprivate var next: TriState {
        switch self {
        case .off: .included
        case .included: .excluded
        case .excluded: .off
        }
    }

    fileprivate func tint(_ included: Color) -> Color? {
        switch self {
        case .off: nil
        case .included: included
        case .excluded: .dangerText
        }
    }

    fileprivate var glyph: String? {
        switch self {
        case .off: nil
        case .included: "checkmark.circle.fill"
        case .excluded: "minus.circle.fill"
        }
    }
}
