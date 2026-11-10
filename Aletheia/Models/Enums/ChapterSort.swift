//
//  ChapterSort.swift
//  Aletheia
//
//  Created by Angelo Carasig on 29/8/2026.
//

enum ChapterSort: String, Codable, Sendable, CaseIterable {
    case numberDescending
    case numberAscending
    case dateNewest
    case dateOldest

    var ascending: Bool {
        self == .numberAscending || self == .dateOldest
    }

    var label: String {
        switch self {
        case .numberDescending: "Latest Chapter"
        case .numberAscending: "First Chapter"
        case .dateNewest: "Newest Release"
        case .dateOldest: "Oldest Release"
        }
    }
}
