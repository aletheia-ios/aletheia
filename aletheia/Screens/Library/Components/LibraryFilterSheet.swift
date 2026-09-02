//
//  LibraryFilterSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import SwiftUI

struct LibraryFilterSheet: View {
    @Binding var filter: LibraryFilter
    var tags: [LibraryViewModel.Option<TagRecord.ID>] = []
    var authors: [LibraryViewModel.Option<AuthorRecord.ID>] = []
    var sources: [LibraryViewModel.Option<SourceRecord.ID>] = []
    var trackers: [TrackerFilter] = []

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    private enum Motion {
        static let settle: Animation = .snappy(duration: 0.14)
        static let glyph: Animation = .snappy(duration: 0.1)
    }

    private enum Titles {
        static let progress = "Progress"
        static let status = "Reading Status"
        static let publication = "Publication"
        static let rating = "Rating"
        static let tags = "Tags"
        static let authors = "Authors"
        static let sources = "Sources"
        static let trackers = "Tracking"
    }

    private enum Threshold {
        static let searchable = 15
        static let shown = 60
    }

    private enum Layout {
        static let artwork: CGFloat = 22
    }

    @State private var expanded: Set<String> = []

    @State private var searches: [String: String] = [:]

    private var subtitle: Text {
        if filter.isActive {
            Text("^[\(filter.count) filter](inflect: true) applied")
        } else {
            Text("No filters applied")
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ReadState.ordered, id: \.self) { state in
                        Row(
                            state.label,
                            state: filter.readStates.contains(state) ? .included : .off
                        ) {
                            filter.readStates.toggle(state)
                        }
                    }
                } header: {
                    Text(Titles.progress)
                } footer: {
                    Text("Not Read Lately covers series you're reading but haven't opened in two months.")
                }

                Section {
                    ForEach(Status.ordered, id: \.self) { option in
                        TriRow(option.label, selection: $filter.statuses, key: option)
                    }
                } header: {
                    Text(Titles.status)
                } footer: {
                    Text("Tap once to keep only these. Tap again to hide them instead.")
                }

                Section(Titles.publication) {
                    ForEach(Publication.ordered, id: \.self) { option in
                        TriRow(option.label, selection: $filter.publications, key: option)
                    }
                }

                Section {
                    ForEach(Classification.ordered, id: \.self) { option in
                        TriRow(option.label, selection: $filter.classifications, key: option)
                    }
                } header: {
                    Text(Titles.rating)
                } footer: {
                    Text("Unrated means no source rated it, not that it's safe.")
                }

                if !tags.isEmpty {
                    Collapsible(
                        Titles.tags,
                        icon: "tag",
                        options: tags,
                        id: \.id,
                        label: \.name,
                        searchFirst: true,
                        note: "Hiding wins: a series with a hidden tag stays out even if it matches everything else.",
                        selection: $filter.tags
                    )
                }

                if !authors.isEmpty {
                    Collapsible(
                        Titles.authors,
                        icon: "person",
                        options: authors,
                        id: \.id,
                        label: \.name,
                        searchFirst: true,
                        note:
                            "Hiding wins: a series with a hidden author stays out even if it matches everything else.",
                        selection: $filter.authors
                    )
                }

                if !sources.isEmpty {
                    Collapsible(
                        Titles.sources,
                        icon: "square.stack.3d.up",
                        options: sources,
                        id: \.id,
                        label: \.name,
                        artwork: \.artwork,
                        selection: $filter.sources
                    )
                }

                if !trackers.isEmpty {
                    Collapsible(
                        Titles.trackers,
                        icon: "app.connected.to.app.below.fill",
                        options: trackers,
                        id: \.self,
                        label: \.label,
                        artwork: \.artwork,
                        note: "Not Linked: series not tracked on any service.",
                        selection: $filter.trackers
                    )
                }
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
        .sensoryFeedback(.selection, trigger: filter.count)
        .task { seed() }
    }

    private func seed() {
        guard expanded.isEmpty else { return }

        if !filter.tags.isEmpty { expanded.insert(Titles.tags) }
        if !filter.authors.isEmpty { expanded.insert(Titles.authors) }
        if !filter.sources.isEmpty { expanded.insert(Titles.sources) }
        if !filter.trackers.isEmpty { expanded.insert(Titles.trackers) }
    }
}

extension LibraryFilterSheet {
    fileprivate func Collapsible<Option: Hashable, Key: Hashable>(
        _ title: String,
        icon: String,
        options: [Option],
        id: KeyPath<Option, Key>,
        label: KeyPath<Option, String>,
        artwork: KeyPath<Option, ImageResource?>? = nil,
        searchFirst: Bool = false,
        note: String? = nil,
        selection: Binding<TriSet<Key>>
    ) -> some View {
        let shown = visible(
            options, in: title, id: id, label: label,
            searchFirst: searchFirst, selection: selection
        )

        return Section {
            DisclosureGroup(isExpanded: expansion(of: title)) {
                if searchFirst || options.count > Threshold.searchable {
                    Searchbar(
                        searchText: Binding(
                            get: { searches[title] ?? "" },
                            set: { searches[title] = $0 }
                        ),
                        placeholder: "Search \(options.count) \(title.lowercased())",
                        style: .inline
                    )
                }

                if shown.isEmpty {
                    Text(searches[title]?.isEmpty == false ? "No matches" : "Type to find a tag")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(shown, id: id) { option in
                        let key = option[keyPath: id]

                        TriRow(
                            option[keyPath: label],
                            artwork: artwork.flatMap { option[keyPath: $0] },
                            selection: selection,
                            key: key
                        )
                    }
                }
            } label: {
                Header(title, icon: icon, count: selection.wrappedValue.count)
            }
        } footer: {
            if let note {
                Text(note)
            }
        }
    }

    private func expansion(of title: String) -> Binding<Bool> {
        Binding(
            get: { expanded.contains(title) },
            set: { open in
                withAnimation(Motion.settle) {
                    if open { expanded.insert(title) } else { expanded.remove(title) }
                }
            }
        )
    }

    fileprivate func Header(_ title: String, icon: String, count: Int) -> some View {
        let isActive = count > 0

        return HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: icon)
                .symbolVariant(isActive ? .fill : .none)
                .font(.subheadline)
                .frame(width: dimensions.size.icon20)
                .foregroundStyle(isActive ? AnyShapeStyle(.brand) : AnyShapeStyle(.secondary))
                .contentTransition(.symbolEffect(.replace))

            Text(title)

            Spacer(minLength: 0)

            if isActive {
                Text("\(count)")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.brand)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
    }
}

extension LibraryFilterSheet {
    enum RowState {
        case off
        case included
        case excluded

        init<Key: Hashable>(_ state: TriSet<Key>.State) {
            switch state {
            case .off: self = .off
            case .included: self = .included
            case .excluded: self = .excluded
            }
        }
    }

    fileprivate func TriRow<Key: Hashable>(
        _ title: String,
        artwork: ImageResource? = nil,
        selection: Binding<TriSet<Key>>,
        key: Key
    ) -> some View {
        Row(
            title,
            artwork: artwork,
            state: RowState(selection.wrappedValue.state(for: key))
        ) {
            selection.wrappedValue.cycle(key)
        }
    }

    fileprivate func Row(
        _ title: String,
        artwork: ImageResource? = nil,
        state: RowState,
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
                    .foregroundStyle(state == .excluded ? AnyShapeStyle(.secondary) : AnyShapeStyle(.textPrimary))
                    .strikethrough(state == .excluded)
                    .lineLimit(1)

                Spacer(minLength: dimensions.spacing.space8)

                Image(systemName: glyph(for: state))
                    .fontWeight(.semibold)
                    .foregroundStyle(tint(for: state))
                    .opacity(state == .off ? 0 : 1)
                    .contentTransition(.symbolEffect(.replace))
            }
            .contentShape(.rect)
            .animation(Motion.glyph, value: state)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(state == .included ? [.isSelected] : [])
        .accessibilityHint(hint(for: state))
    }

    private func glyph(for state: RowState) -> String {
        switch state {
        case .off, .included: "checkmark"
        case .excluded: "minus"
        }
    }

    private func tint(for state: RowState) -> Color {
        switch state {
        case .off, .included: Palette.brand
        case .excluded: Palette.danger
        }
    }

    private func hint(for state: RowState) -> String {
        switch state {
        case .off: "Include"
        case .included: "Exclude"
        case .excluded: "Clear"
        }
    }
}

extension LibraryFilterSheet {
    fileprivate func visible<Option: Hashable, Key: Hashable>(
        _ options: [Option],
        in title: String,
        id: KeyPath<Option, Key>,
        label: KeyPath<Option, String>,
        searchFirst: Bool,
        selection: Binding<TriSet<Key>>
    ) -> [Option] {
        let query = (searches[title] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let chosen = options.filter { selection.wrappedValue.contains($0[keyPath: id]) }

        guard !query.isEmpty else {
            guard !searchFirst else { return chosen }
            guard options.count > Threshold.shown else { return options }

            let rest = options.filter { !selection.wrappedValue.contains($0[keyPath: id]) }
            return chosen + rest.prefix(Threshold.shown - chosen.count)
        }

        return options.filter { $0[keyPath: label].localizedCaseInsensitiveContains(query) }
    }
}

#Preview("Filters") {
    @Previewable @State var filter = LibraryFilter()

    Color.clear.sheet(isPresented: .constant(true)) {
        LibraryFilterSheet(filter: $filter)
    }
}
