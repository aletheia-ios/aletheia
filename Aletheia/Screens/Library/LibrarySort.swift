//
//  LibrarySort.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

enum LibrarySort: String, Codable, Sendable, CaseIterable, Identifiable {
    case added
    case updated
    case lastRead
    case title
    case unread

    var id: String { rawValue }

    var label: String {
        switch self {
        case .added: "Date Added"
        case .updated: "Last Updated"
        case .lastRead: "Last Read"
        case .title: "Title"
        case .unread: "Unread"
        }
    }

    var icon: String {
        switch self {
        case .added: "calendar.badge.plus"
        case .updated: "arrow.trianglehead.2.clockwise"
        case .lastRead: "book"
        case .title: "textformat"
        case .unread: "envelope.badge"
        }
    }

    func direction(ascending: Bool) -> String {
        switch self {
        case .title: ascending ? "A to Z" : "Z to A"
        case .unread: ascending ? "Fewest First" : "Most First"
        default: ascending ? "Oldest First" : "Newest First"
        }
    }

    var defaultsAscending: Bool {
        self == .title
    }

    func sort(_ entries: [LibraryViewModel.Entry], ascending: Bool) -> [LibraryViewModel.Entry] {
        let sorted: [LibraryViewModel.Entry]

        switch self {
        case .added: sorted = entries.sorted { $0.addedDate < $1.addedDate }
        case .updated: sorted = entries.sorted { $0.updatedDate < $1.updatedDate }
        case .lastRead: sorted = entries.sorted { $0.lastReadDate < $1.lastReadDate }
        case .unread: sorted = entries.sorted { $0.unreadCount < $1.unreadCount }
        case .title:
            sorted = entries.sorted {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        }

        return ascending ? sorted : sorted.reversed()
    }
}
