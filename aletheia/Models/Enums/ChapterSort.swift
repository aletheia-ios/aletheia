//
//  ChapterSort.swift
//  aletheia
//
//  Created by Angelo Carasig on 29/8/2026.
//

enum ChapterSort: String, Codable, Sendable, CaseIterable {
    case numberDescending
    case numberAscending
    case dateNewest
    case dateOldest

    var label: String {
        switch self {
        case .numberDescending: "Latest Chapter"
        case .numberAscending: "First Chapter"
        case .dateNewest: "Newest Release"
        case .dateOldest: "Oldest Release"
        }
    }

    var short: String {
        switch self {
        case .numberDescending: "Latest"
        case .numberAscending: "First"
        case .dateNewest: "Newest"
        case .dateOldest: "Oldest"
        }
    }
}
