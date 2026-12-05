//
//  LibraryFilterMenu.swift
//  Aletheia
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import SwiftUI
import Tagged

struct LibraryFilterMenu {
    var filter: LibraryFilter
    var tags: [LibraryViewModel.Option<TagRecord.ID>] = []
    var authors: [LibraryViewModel.Option<AuthorRecord.ID>] = []
    var sources: [LibraryViewModel.Option<SourceRecord.ID>] = []
    var trackers: [LibraryViewModel.Option<TrackerFilter>] = []
    var collections: [LibraryViewModel.Option<CollectionRecord.ID>] = []
    var scanlators: [LibraryViewModel.Option<ScanlatorRecord.ID>] = []
    var languages: [LibraryViewModel.Option<LanguageCode>] = []
    var tally = LibraryViewModel.Tally()

    enum Group: CaseIterable, Hashable {
        case reading, content, origin, people

        var title: String {
            switch self {
            case .reading: "Reading"
            case .content: "Content"
            case .origin: "Sources"
            case .people: "People"
            }
        }

        var categories: [Category] {
            switch self {
            case .reading: [.status, .chapters, .collections]
            case .content: [.tags, .publication, .rating]
            case .origin: [.sources, .languages, .trackers]
            case .people: [.authors, .scanlators]
            }
        }
    }

    enum Category: CaseIterable, Hashable {
        case status, chapters, collections, tags, publication, rating, sources, languages, trackers,
            authors, scanlators

        static var allCases: [Category] { Group.allCases.flatMap(\.categories) }

        var title: String {
            switch self {
            case .status: "Your Reading Status"
            case .chapters: "Chapters"
            case .collections: "Collections"
            case .publication: "Publication Status"
            case .rating: "Content Rating"
            case .tags: "Tags"
            case .authors: "Authors"
            case .scanlators: "Scanlators"
            case .sources: "Sources"
            case .languages: "Languages"
            case .trackers: "Tracking"
            }
        }

        var icon: String {
            switch self {
            case .status: "bookmark"
            case .chapters: "doc.on.doc"
            case .collections: "rectangle.stack"
            case .publication: "calendar.badge.clock"
            case .rating: "eye.trianglebadge.exclamationmark"
            case .tags: "tag"
            case .authors: "person"
            case .scanlators: "person.3"
            case .sources: "square.stack.3d.up"
            case .languages: "globe"
            case .trackers: "link"
            }
        }

        var isLarge: Bool {
            self == .tags || self == .authors || self == .scanlators
        }

        var group: Group {
            Group.allCases.first { $0.categories.contains(self) } ?? .reading
        }
    }

    struct Choice: Identifiable {
        let id: AnyHashable
        let label: String
        var artwork: Artwork? = nil
        var icon: String? = nil
        var count: Int? = nil
        var tint: Color = .successText
        let state: TriState
        let apply: (inout LibraryFilter, TriState) -> Void

        var title: String {
            state == .excluded ? String(localized: "Exclude \(label)") : label
        }
    }

    struct Hit {
        let category: Category
        let categoryMatches: Bool
        let matches: [Choice]
    }

    var categories: [Category] {
        Category.allCases.filter { category in
            if filter.count(for: category) > 0 { return true }

            return switch category {
            case .tags: !tags.isEmpty
            case .authors: !authors.isEmpty
            case .sources: !sources.isEmpty
            case .trackers: !trackers.isEmpty
            case .collections: !collections.isEmpty
            case .scanlators: !scanlators.isEmpty
            case .languages: languages.count > 1
            case .status, .chapters, .publication, .rating: true
            }
        }
    }

    func categories(in group: Group) -> [Category] {
        categories.filter { $0.group == group }
    }

    var active: [Choice] {
        categories.flatMap(choices(for:)).filter { $0.state != .off }
    }

    func hits(for query: String, limit: Int) -> (hits: [Hit], omitted: Int) {
        guard !query.isEmpty else { return ([], 0) }
        var remaining = limit
        var omitted = 0

        let hits = categories.compactMap { category -> Hit? in
            let matches = choices(for: category).filter {
                $0.label.localizedCaseInsensitiveContains(query)
            }
            let shown = Array(matches.prefix(remaining))
            remaining -= shown.count
            omitted += matches.count - shown.count
            let categoryMatches = category.title.localizedCaseInsensitiveContains(query)
            guard categoryMatches || !shown.isEmpty else { return nil }
            return Hit(category: category, categoryMatches: categoryMatches, matches: shown)
        }
        return (hits, omitted)
    }

    func featured(for category: Category, limit: Int) -> (choices: [Choice], total: Int) {
        let all = choices(for: category)
        guard category.isLarge else { return (all, all.count) }

        let common = all.sorted { ($0.count ?? 0) > ($1.count ?? 0) }.prefix(limit)
        let ids = Set(common.map(\.id))
        let chosen = all.filter { $0.state != .off && !ids.contains($0.id) }

        guard category != .authors else { return (common + chosen, all.count) }
        let shown = (common + chosen).sorted {
            $0.label.localizedStandardCompare($1.label) == .orderedAscending
        }
        return (shown, all.count)
    }

    func choices(for category: Category) -> [Choice] {
        switch category {
        case .status:
            Status.ordered.map { status in
                Choice(
                    id: status, label: status.label, icon: status.icon,
                    count: tally.statuses[status] ?? 0,
                    tint: status.tint, state: filter.statuses.state(for: status)
                ) { $0.statuses.set(status, to: $1) }
            }
        case .chapters:
            [
                Choice(
                    id: DownloadFilter.downloaded, label: DownloadFilter.downloaded.label,
                    icon: "arrow.down.circle", count: tally.downloaded,
                    state: filter.downloads.state(for: .downloaded)
                ) { $0.downloads.set(.downloaded, to: $1) },
                Choice(
                    id: ProgressFilter.unread, label: ProgressFilter.unread.label,
                    icon: "bell.badge", count: tally.unread,
                    state: filter.progress.state(for: .unread)
                ) { $0.progress.set(.unread, to: $1) },
            ]
        case .publication:
            Publication.ordered.map { publication in
                Choice(
                    id: publication, label: publication.label, icon: publication.icon,
                    count: tally.publications[publication] ?? 0, tint: publication.tone.tint,
                    state: filter.publications.state(for: publication)
                ) { $0.publications.set(publication, to: $1) }
            }
        case .rating:
            Classification.ordered.map { rating in
                Choice(
                    id: rating, label: rating.label, icon: rating.icon,
                    count: tally.classifications[rating] ?? 0, tint: rating.tone.tint,
                    state: filter.classifications.state(for: rating)
                ) { $0.classifications.set(rating, to: $1) }
            }
        case .tags: tri(tags, in: \.tags)
        case .authors: tri(authors, in: \.authors)
        case .scanlators: tri(scanlators, in: \.scanlators)
        case .sources: tri(sources, in: \.sources)
        case .trackers: tri(trackers, in: \.trackers)
        case .collections: tri(collections, in: \.collections)
        case .languages: tri(languages, in: \.languages)
        }
    }

    private func tri<Key: Hashable & Codable>(
        _ options: [LibraryViewModel.Option<Key>],
        icon: String? = nil,
        in selection: WritableKeyPath<LibraryFilter, TriSet<Key>>
    ) -> [Choice] {
        let current = filter[keyPath: selection]

        return options.map { option in
            Choice(
                id: option.id,
                label: option.name,
                artwork: option.artwork,
                icon: option.artwork == nil ? icon : nil,
                count: option.count,
                state: current.state(for: option.id)
            ) { filter, state in filter[keyPath: selection].set(option.id, to: state) }
        }
    }

    var rule: Rule? {
        guard filter.isActive, !filter.sources.contains(LibraryFilter.detachedSource) else {
            return nil
        }

        var children: [Rule] = []

        func add<Key>(
            _ field: RuleField, _ set: TriSet<Key>, all: Bool = false, value: (Key) -> RuleValue?
        ) {
            let included = set.included.compactMap(value)
            let excluded = set.excluded.compactMap(value)
            let condition = { (value: RuleValue) in
                Rule.condition(RuleCondition(field: field, comparator: .is, value: value))
            }

            if !included.isEmpty {
                children.append(
                    .group(RuleGroup(op: all ? .all : .any, children: included.map(condition))))
            }
            if !excluded.isEmpty {
                children.append(.group(RuleGroup(op: .none, children: excluded.map(condition))))
            }
        }

        func names<Key>(_ options: [LibraryViewModel.Option<Key>]) -> [Key: String] {
            Dictionary(options.compactMap { option in option.reference.map { (option.id, $0) } }) {
                first, _ in first
            }
        }

        add(.status, filter.statuses) { .choice($0.rawValue) }
        add(.publication, filter.publications) { .choice($0.rawValue) }
        add(.rating, filter.classifications) { .choice($0.rawValue) }
        add(.downloaded, filter.downloads) { _ in .flag(true) }
        add(.language, filter.languages) { .choice($0.rawValue) }

        let tagNames = names(tags)
        add(.tag, filter.tags, all: filter.matchAllTags) { tagNames[$0].map(RuleValue.reference) }
        let authorNames = names(authors)
        add(.author, filter.authors) { authorNames[$0].map(RuleValue.reference) }
        let scanlatorNames = names(scanlators)
        add(.scanlator, filter.scanlators) { scanlatorNames[$0].map(RuleValue.reference) }
        let collectionNames = names(collections)
        add(.collection, filter.collections) { collectionNames[$0].map(RuleValue.reference) }
        let slugs = names(sources)
        add(.source, filter.sources) { slugs[$0].map(RuleValue.reference) }

        let linked = TriSet(
            included: Set(filter.trackers.included.compactMap(\.tracker)),
            excluded: Set(filter.trackers.excluded.compactMap(\.tracker)))
        add(.tracker, linked) { .reference($0.rawValue) }

        if filter.trackers.included.contains(.untracked) {
            children.append(
                .condition(RuleCondition(field: .tracked, comparator: .is, value: .flag(false))))
        }
        if filter.trackers.excluded.contains(.untracked) {
            children.append(
                .condition(RuleCondition(field: .tracked, comparator: .is, value: .flag(true))))
        }

        if filter.progress.included.contains(.unread) {
            children.append(
                .condition(RuleCondition(field: .unread, comparator: .atLeast, value: .number(1))))
        }
        if filter.progress.excluded.contains(.unread) {
            children.append(
                .condition(RuleCondition(field: .unread, comparator: .is, value: .number(0))))
        }

        return children.isEmpty ? nil : .group(RuleGroup(op: .all, children: children))
    }
}

extension LibraryFilter {
    mutating func clear(_ category: LibraryFilterMenu.Category) {
        switch category {
        case .status: statuses = TriSet()
        case .chapters:
            downloads = TriSet()
            progress = TriSet()
        case .publication: publications = TriSet()
        case .rating: classifications = TriSet()
        case .tags:
            tags = TriSet()
            matchAllTags = false
        case .authors: authors = TriSet()
        case .scanlators: scanlators = TriSet()
        case .sources: sources = TriSet()
        case .trackers: trackers = TriSet()
        case .collections: collections = TriSet()
        case .languages: languages = TriSet()
        }
    }

    func count(for category: LibraryFilterMenu.Category) -> Int {
        switch category {
        case .status: statuses.count
        case .chapters: downloads.count + progress.count
        case .publication: publications.count
        case .rating: classifications.count
        case .tags: tags.count
        case .authors: authors.count
        case .scanlators: scanlators.count
        case .sources: sources.count
        case .trackers: trackers.count
        case .collections: collections.count
        case .languages: languages.count
        }
    }

    func count(for group: LibraryFilterMenu.Group) -> Int {
        group.categories.reduce(0) { $0 + count(for: $1) }
    }
}

extension Palette.Tone {
    fileprivate var tint: Color {
        self == .neutral ? .textPrimary : text
    }
}

extension Publication {
    var icon: String {
        switch self {
        case .Ongoing: "play.circle"
        case .Hiatus: "pause.circle"
        case .Completed: "checkmark.seal"
        case .Cancelled: "xmark.octagon"
        case .Unknown: "questionmark.circle"
        }
    }
}

extension Classification {
    var icon: String {
        switch self {
        case .Safe: "checkmark.shield"
        case .Suggestive: "shield.lefthalf.filled"
        case .Explicit: "exclamationmark.shield"
        case .Unknown: "shield.slash"
        }
    }
}
