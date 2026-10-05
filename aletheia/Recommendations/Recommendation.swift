//
//  Recommendation.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation

struct Recommendation: Sendable, Identifiable, Hashable {
    let id: Int32
    let title: String
    let cover: URL?
    let synopsis: String?
    let tags: [String]
    let creators: [String]
    let type: CatalogType
    let classification: Classification
    let publication: Publication
    let year: Int?
}

enum CatalogType: String, Sendable, CaseIterable {
    case manga, manhwa, manhua, oel, novel, other

    var label: String {
        switch self {
        case .manga: "Manga"
        case .manhwa: "Manhwa"
        case .manhua: "Manhua"
        case .oel: "OEL"
        case .novel: "Novel"
        case .other: "Other"
        }
    }

    static func guess(tags: [String], titles: [String]) -> CatalogType {
        let keys = Set(tags.map(V3Text.normalise))
        if keys.contains("manhwa") { return .manhwa }
        if keys.contains("manhua") { return .manhua }
        guard !keys.isDisjoint(with: ["longstrip", "long strip", "webtoon", "webtoons"]) else {
            return .manga
        }

        let scalars = titles.flatMap(\.unicodeScalars)
        let han = scalars.contains {
            (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value)
        }
        let hangulOrKana = scalars.contains {
            (0xAC00...0xD7AF).contains($0.value) || (0x1100...0x11FF).contains($0.value)
                || (0x3130...0x318F).contains($0.value) || (0x3040...0x30FF).contains($0.value)
        }
        return han && !hangulOrKana ? .manhua : .manhwa
    }
}
