//
//  AtsumaruSource+Vocabulary.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension AtsumaruSource {
    static let tags: [SourceFilter.Option] = load("atsumaru-tags")

    private static func load(_ resource: String) -> [SourceFilter.Option] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let entries = try? JSONDecoder().decode([Entry].self, from: data)
        else {
            AppLog.shared.log(
                "vocabulary \(resource).json missing or unreadable", level: .warning,
                category: "source")
            return []
        }

        return entries.map {
            .init(id: $0.id, name: $0.name, sensitivity: $0.sensitive ? .suggestive : .none)
        }
    }

    private struct Entry: Decodable {
        let id: String
        let name: String
        let sensitive: Bool

        enum CodingKeys: String, CodingKey {
            case id, name
            case sensitive = "nsfw"
        }
    }
}
