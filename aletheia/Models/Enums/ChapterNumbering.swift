//
//  ChapterNumbering.swift
//  aletheia
//
//  Created by Angelo Carasig on 29/8/2026.
//

enum ChapterNumbering: String, Codable, Sendable, CaseIterable {
    case all
    case whole
    case split

    var label: String {
        switch self {
        case .all: "All Chapters"
        case .whole: "Whole Only"
        case .split: "Split Only"
        }
    }

    var short: String {
        switch self {
        case .all: "All"
        case .whole: "Whole"
        case .split: "Split"
        }
    }

    var detail: String {
        switch self {
        case .all: "Every chapter, whole and split"
        case .whole: "Hides 3.1, 3.2 and the like"
        case .split: "Hides 3, 4 and the like"
        }
    }
}
