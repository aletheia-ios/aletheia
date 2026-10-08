//
//  LibraryFilterMenu.swift
//  aletheia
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

    enum Category: CaseIterable, Hashable {
        case status, downloads, tags, publication, sources, authors, rating, trackers

        var title: String {
            switch self {
            case .status: "Your Reading Status"
            case .downloads: "Downloads"
            case .publication: "Publication Status"
            case .rating: "Content Rating"
            case .tags: "Tags"
            case .authors: "Authors"
            case .sources: "Sources"
            case .trackers: "Tracking"
            }
        }

        var icon: String {
            switch self {
            case .status: "bookmark"
            case .downloads: "arrow.down.to.line"
            case .publication: "calendar"
            case .rating: "shield"
            case .tags: "tag"
            case .authors: "person"
            case .sources: "square.stack.3d.up"
            case .trackers: "app.connected.to.app.below.fill"
            }
        }

        var note: LocalizedStringKey? {
            switch self {
            case .rating: "Unrated means no source has rated it, not that it's safe."
            case .tags: "A series with an excluded tag is hidden even if everything else matches."
            case .authors:
                "A series with an excluded author is hidden even if everything else matches."
            case .sources: "Disconnected covers series on a source that's no longer installed."
            case .trackers: "Not Linked covers series not linked to any tracker."
            case .status, .downloads, .publication: nil
            }
        }

        var searchFirst: Bool {
            self == .tags || self == .authors
        }

        static let quick: [Category] = [.status, .downloads]
    }

    struct Choice: Identifiable {
        let id: AnyHashable
        let label: String
        var artwork: Artwork? = nil
        var icon: String? = nil
        var detail: String? = nil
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
            case .status, .downloads, .publication, .rating: true
            }
        }
    }

    var refinements: [Category] {
        categories.filter { !Category.quick.contains($0) }
    }

    var active: [Choice] {
        categories.flatMap(choices(for:)).filter { $0.state != .off }
    }

    func hits(for query: String, limit: Int) -> (hits: [Hit], omitted: Int) {
        guard !query.isEmpty else { return ([], 0) }
        var remaining = limit
        var omitted = 0

        let hits = categories.compactMap { category -> Hit? in
            let matches = choices(for: category).filter { $0.label.localizedCaseInsensitiveContains(query) }
            let shown = Array(matches.prefix(remaining))
            remaining -= shown.count
            omitted += matches.count - shown.count
            let categoryMatches = category.title.localizedCaseInsensitiveContains(query)
            guard categoryMatches || !shown.isEmpty else { return nil }
            return Hit(category: category, categoryMatches: categoryMatches, matches: shown)
        }
        return (hits, omitted)
    }

    func choices(for category: Category) -> [Choice] {
        switch category {
        case .status: tri(Status.ordered, id: \.self, label: \.label, icon: \.icon, in: \.statuses)
        case .downloads: tri(DownloadFilter.allCases, id: \.self, label: \.label, in: \.downloads)
        case .publication: tri(Publication.ordered, id: \.self, label: \.label, in: \.publications)
        case .rating: tri(Classification.ordered, id: \.self, label: \.label, in: \.classifications)
        case .tags: tri(tags, id: \.id, label: \.name, in: \.tags)
        case .authors: tri(authors, id: \.id, label: \.name, in: \.authors)
        case .sources: tri(sources, id: \.id, label: \.name, artwork: \.artwork, detail: Self.detail, in: \.sources)
        case .trackers:
            tri(trackers, id: \.id, label: \.name, artwork: \.artwork, detail: Self.detail, in: \.trackers)
        }
    }

    private func tri<Option, Key: Hashable & Codable>(
        _ options: [Option],
        id: KeyPath<Option, Key>,
        label: KeyPath<Option, String>,
        artwork: KeyPath<Option, Artwork?>? = nil,
        icon: KeyPath<Option, String>? = nil,
        detail: (Option) -> String? = { _ in nil },
        in selection: WritableKeyPath<LibraryFilter, TriSet<Key>>
    ) -> [Choice] {
        let current = filter[keyPath: selection]

        return options.map { option in
            let key = option[keyPath: id]

            return Choice(
                id: key,
                label: option[keyPath: label],
                artwork: artwork.flatMap { option[keyPath: $0] },
                icon: icon.map { option[keyPath: $0] },
                detail: detail(option),
                state: current.state(for: key)
            ) { filter, state in filter[keyPath: selection].set(key, to: state) }
        }
    }

    private static func detail<Key>(_ option: LibraryViewModel.Option<Key>) -> String? {
        guard let count = option.count else { return nil }
        let parts = [String(localized: "\(count) series"), option.version, option.hash].compactMap(\.self)
        return parts.joined(separator: " · ")
    }
}

extension LibraryFilter {
    mutating func clear(_ category: LibraryFilterMenu.Category) {
        switch category {
        case .status: statuses = TriSet()
        case .downloads: downloads = TriSet()
        case .publication: publications = TriSet()
        case .rating: classifications = TriSet()
        case .tags: tags = TriSet()
        case .authors: authors = TriSet()
        case .sources: sources = TriSet()
        case .trackers: trackers = TriSet()
        }
    }

    func count(for category: LibraryFilterMenu.Category) -> Int {
        switch category {
        case .status: statuses.count
        case .downloads: downloads.count
        case .publication: publications.count
        case .rating: classifications.count
        case .tags: tags.count
        case .authors: authors.count
        case .sources: sources.count
        case .trackers: trackers.count
        }
    }
}
