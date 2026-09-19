//
//  LibraryFilter.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation
import SwiftUI
import Tagged

struct LibraryFilter: Equatable, Codable {
    var statuses = TriSet<Status>()
    var publications = TriSet<Publication>()
    var classifications = TriSet<Classification>()
    var downloads = TriSet<DownloadFilter>()

    var tags = TriSet<TagRecord.ID>()
    var authors = TriSet<AuthorRecord.ID>()
    var sources = TriSet<SourceRecord.ID>()
    var trackers = TriSet<TrackerFilter>()

    static let detachedSource = SourceRecord.ID(rawValue: -1)

    var isActive: Bool {
        count > 0
    }

    var count: Int {
        statuses.count
            + publications.count
            + classifications.count
            + downloads.count
            + tags.count
            + authors.count
            + sources.count
            + trackers.count
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        statuses = try container.decodeIfPresent(TriSet<Status>.self, forKey: .statuses) ?? TriSet()
        publications =
            try container.decodeIfPresent(TriSet<Publication>.self, forKey: .publications)
            ?? TriSet()
        classifications =
            try container.decodeIfPresent(TriSet<Classification>.self, forKey: .classifications)
            ?? TriSet()
        downloads = try container.decodeIfPresent(TriSet<DownloadFilter>.self, forKey: .downloads) ?? TriSet()
        tags = try container.decodeIfPresent(TriSet<TagRecord.ID>.self, forKey: .tags) ?? TriSet()
        authors =
            try container.decodeIfPresent(TriSet<AuthorRecord.ID>.self, forKey: .authors) ?? TriSet()
        sources =
            try container.decodeIfPresent(TriSet<SourceRecord.ID>.self, forKey: .sources) ?? TriSet()
        trackers =
            try container.decodeIfPresent(TriSet<TrackerFilter>.self, forKey: .trackers) ?? TriSet()
    }

    func matches(_ entry: LibraryViewModel.Entry) -> Bool {
        if !statuses.matches(entry.status) {
            return false
        }

        if !publications.isEmpty {
            guard let publication = entry.publication, publications.matches(publication) else {
                return false
            }
        }

        if !classifications.isEmpty {
            guard let classification = entry.classification,
                classifications.matches(classification)
            else { return false }
        }

        return true
    }

    func matches(
        tagIDs: Set<TagRecord.ID>,
        authorIDs: Set<AuthorRecord.ID>,
        sourceIDs: Set<SourceRecord.ID>,
        linked: Set<Tracker>,
        downloaded: Bool
    ) -> Bool {
        if !downloads.matchesAny(downloaded ? [.downloaded] : []) {
            return false
        }

        if !tags.matchesAny(tagIDs) {
            return false
        }

        if !authors.matchesAny(authorIDs) {
            return false
        }

        if !sources.matchesAny(sourceIDs) {
            return false
        }

        if !trackers.excluded.isEmpty, trackers.excluded.contains(where: { $0.matches(linked) }) {
            return false
        }

        if !trackers.included.isEmpty, !trackers.included.contains(where: { $0.matches(linked) }) {
            return false
        }

        return true
    }

    mutating func clear() {
        statuses = TriSet()
        publications = TriSet()
        classifications = TriSet()
        downloads = TriSet()
        tags = TriSet()
        authors = TriSet()
        sources = TriSet()
        trackers = TriSet()
    }
}

enum TriState { case off, included, excluded }

struct TriSet<Element: Hashable & Codable>: Equatable, Codable {
    var included: Set<Element> = []
    var excluded: Set<Element> = []

    var isEmpty: Bool { included.isEmpty && excluded.isEmpty }
    var count: Int { included.count + excluded.count }

    func contains(_ element: Element) -> Bool {
        included.contains(element) || excluded.contains(element)
    }

    func state(for element: Element) -> TriState {
        if included.contains(element) { return .included }
        if excluded.contains(element) { return .excluded }
        return .off
    }

    mutating func set(_ element: Element, to state: TriState) {
        included.remove(element)
        excluded.remove(element)

        switch state {
        case .off: break
        case .included: included.insert(element)
        case .excluded: excluded.insert(element)
        }
    }

    func matches(_ value: Element) -> Bool {
        if excluded.contains(value) { return false }
        if !included.isEmpty, !included.contains(value) { return false }
        return true
    }

    func matchesAny(_ values: Set<Element>) -> Bool {
        if !excluded.isDisjoint(with: values) { return false }
        if !included.isEmpty, included.isDisjoint(with: values) { return false }
        return true
    }
}

enum TrackerFilter: Codable, Hashable {
    case linked(Tracker)
    case untracked

    var tracker: Tracker? {
        switch self {
        case .linked(let tracker): tracker
        case .untracked: nil
        }
    }

    var label: String {
        tracker?.name ?? "Not Linked"
    }

    var artwork: Artwork? {
        tracker.map { .asset(ImageResource(name: $0.icon, bundle: .main)) }
    }

    func matches(_ linked: Set<Tracker>) -> Bool {
        guard let tracker else { return linked.isEmpty }
        return linked.contains(tracker)
    }

    static var ordered: [TrackerFilter] {
        Tracker.allCases.map(TrackerFilter.linked) + [.untracked]
    }
}

extension TrackerFilter {
    private static let untrackedKey = "untracked"

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if raw == Self.untrackedKey {
            self = .untracked
        } else if let tracker = Tracker(rawValue: raw.lowercased()) {
            self = .linked(tracker)
        } else {
            throw DecodingError.dataCorruptedError(
                in: try decoder.singleValueContainer(),
                debugDescription: "unknown tracker filter '\(raw)'"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(tracker?.rawValue ?? Self.untrackedKey)
    }
}

enum DownloadFilter: String, CaseIterable, Codable {
    case downloaded

    var label: String {
        switch self {
        case .downloaded: "Downloaded"
        }
    }
}

extension Set {
    mutating func toggle(_ element: Element) {
        if contains(element) {
            remove(element)
        } else {
            insert(element)
        }
    }
}

extension Status {
    static var ordered: [Status] {
        [.reading, .planning, .paused, .completed, .dropped]
    }
}

extension Publication {
    var label: String {
        switch self {
        case .Unknown: "Unknown"
        case .Ongoing: "Ongoing"
        case .Completed: "Completed"
        case .Hiatus: "Hiatus"
        case .Cancelled: "Cancelled"
        }
    }

    static var ordered: [Publication] {
        [.Ongoing, .Hiatus, .Completed, .Cancelled, .Unknown]
    }
}

extension Classification {
    var label: String {
        switch self {
        case .Unknown: "Unrated"
        case .Safe: "Safe"
        case .Suggestive: "Suggestive"
        case .Explicit: "Explicit"
        }
    }

    static var ordered: [Classification] {
        [.Safe, .Suggestive, .Explicit, .Unknown]
    }
}
