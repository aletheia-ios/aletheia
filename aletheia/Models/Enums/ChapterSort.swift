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
        case .numberDescending: "Latest"
        case .numberAscending: "First"
        case .dateNewest: "Recent"
        case .dateOldest: "Oldest"
        }
    }

    var icon: String {
        switch self {
        case .numberDescending: "sparkles"
        case .numberAscending: "1.circle"
        case .dateNewest: "clock"
        case .dateOldest: "clock.arrow.circlepath"
        }
    }
}
