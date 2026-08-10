//
//  LibraryFilter.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation
import Tagged

struct LibraryFilter: Equatable, Codable {
    var statuses: Set<Status> = []
    var publications: Set<Publication> = []
    var classifications: Set<Classification> = []
    var readStates: Set<ReadState> = []

    var tags: Set<TagRecord.ID> = []
    var sources: Set<SourceRecord.ID> = []

    static let detachedSource = SourceRecord.ID(rawValue: -1)

    var isActive: Bool {
        count > 0
    }

    var count: Int {
        statuses.count
            + publications.count
            + classifications.count
            + readStates.count
            + tags.count
            + sources.count
    }

    func matches(_ entry: LibraryViewModel.Entry, asOf: Date) -> Bool {
        if !statuses.isEmpty, !statuses.contains(entry.status) {
            return false
        }

        if !readStates.isEmpty, !readStates.contains(where: { $0.matches(entry, asOf: asOf) }) {
            return false
        }

        if !publications.isEmpty {
            guard let publication = entry.publication, publications.contains(publication) else {
                return false
            }
        }

        if !classifications.isEmpty {
            guard let classification = entry.classification,
                  classifications.contains(classification)
            else { return false }
        }

        return true
    }

    func matches(tagIDs: Set<TagRecord.ID>, sourceIDs: Set<SourceRecord.ID>) -> Bool {
        if !tags.isEmpty, tags.isDisjoint(with: tagIDs) {
            return false
        }

        if !sources.isEmpty, sources.isDisjoint(with: sourceIDs) {
            return false
        }

        return true
    }

    mutating func clear() {
        statuses = []
        publications = []
        classifications = []
        readStates = []
        tags = []
        sources = []
    }
}

enum ReadState: String, CaseIterable, Codable {
    case unread
    case inProgress
    case finished
    case stale

    private enum Rule {
        static let stale: TimeInterval = 60 * 24 * 60 * 60
    }

    var label: String {
        switch self {
        case .unread: "Unread"
        case .inProgress: "In Progress"
        case .finished: "Caught Up"
        case .stale: "Not Read Lately"
        }
    }

    func matches(_ entry: LibraryViewModel.Entry, asOf: Date) -> Bool {
        switch self {
        case .unread: entry.lastReadDate == .distantPast
        case .inProgress: entry.lastReadDate > .distantPast && entry.unreadCount > 0
        case .finished: entry.unreadCount == 0
        case .stale:
            entry.status == .reading
                && entry.lastReadDate > .distantPast
                && asOf.timeIntervalSince(entry.lastReadDate) > Rule.stale
        }
    }

    static var ordered: [ReadState] {
        [.unread, .inProgress, .finished, .stale]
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
