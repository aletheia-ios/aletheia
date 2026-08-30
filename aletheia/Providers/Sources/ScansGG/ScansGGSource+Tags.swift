//
//  ScansGGSource+Tags.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension ScansGGSource {
    struct Tag {
        let id: Int
        let name: String
        let sensitivity: SourceFilter.Sensitivity

        init(_ id: Int, _ name: String, _ sensitivity: SourceFilter.Sensitivity = .none) {
            self.id = id
            self.name = name
            self.sensitivity = sensitivity
        }
    }

    static let tags: [Tag] = [
        .init(1, "Fantasy"), .init(2, "Romance"), .init(3, "Shoujo"), .init(4, "Comedy"),
        .init(5, "Drama"), .init(6, "Slice Of Life"), .init(7, "School Life"), .init(8, "Thriller"),
        .init(9, "Josei"), .init(10, "Action"), .init(11, "Seinen"), .init(12, "Historical"),
        .init(13, "Shounen"), .init(14, "Sports"), .init(15, "Supernatural"),
        .init(16, "Adventure"),
        .init(17, "Sci-fi"), .init(18, "Martial Arts"), .init(19, "Mystery"), .init(20, "Horror"),
        .init(21, "Mature", .suggestive), .init(22, "Psychological"), .init(23, "Suspense"),
        .init(24, "Gender Bender"), .init(25, "Tragedy"), .init(26, "Harem"),
        .init(27, "Boys Love", .suggestive), .init(28, "Shounen Ai"),
        .init(29, "Yaoi", .suggestive),
        .init(30, "Shoujo Ai"), .init(31, "Yuri", .suggestive), .init(32, "Gourmet"),
        .init(33, "Adult", .adult), .init(34, "Erotica", .adult), .init(35, "Smut", .adult),
        .init(36, "Music"), .init(37, "Ecchi", .suggestive), .init(38, "Shotacon", .adult),
        .init(39, "Mecha"), .init(40, "Hentai", .adult), .init(41, "Girls Love", .suggestive),
        .init(42, "Doujinshi", .suggestive), .init(43, "Mahou Shoujo"),
        .init(44, "Lolicon", .adult),
        .init(45, "Award Winning"), .init(46, "Avant Garde"), .init(47, "Survival"),
        .init(48, "Male Protagonist"), .init(49, "Regression"),
    ]

    static let options: [SourceFilter.Option] = tags.map {
        .init(id: String($0.id), name: $0.name, sensitivity: $0.sensitivity)
    }

    static let names: [Int: String] = Dictionary(
        uniqueKeysWithValues: tags.map { ($0.id, $0.name) }
    )

    static let adult: Set<Int> = Set(tags.filter { $0.sensitivity == .adult }.map(\.id))
    static let suggestive: Set<Int> = Set(
        tags.filter { $0.sensitivity == .suggestive }.map(\.id))
}

extension ScansGGSource.Tag {
    static var options: [SourceFilter.Option] { ScansGGSource.options }
}
