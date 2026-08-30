//
//  NHentaiSource+Vocabulary.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension NHentaiSource {
    static let filters: [SourceFilter] = {
        let vocabulary = load("nhentai-tags")
        let namespaces: [(scope: String, name: String)] = [
            ("tag", "Tags"),
            ("artist", "Artists"),
            ("character", "Characters"),
            ("parody", "Parodies"),
            ("group", "Groups"),
        ]
        return namespaces.map { scope, name in
            var seen = Set<String>()
            let options: [SourceFilter.Option] = (vocabulary[scope] ?? []).compactMap { entry in
                guard seen.insert(entry.name).inserted else { return nil }
                return .init(id: entry.name, name: titled(entry.name))
            }
            return .multiSelect(id: scope, name: name, options: options, canExclude: true)
        }
    }()

    private static func load(_ resource: String) -> [String: [Entry]] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let entries = try? JSONDecoder().decode([String: [Entry]].self, from: data)
        else {
            AppLog.shared.log(
                "vocabulary \(resource).json missing or unreadable", level: .warning,
                category: "source")
            return [:]
        }
        return entries
    }

    struct Entry: Decodable {
        let name: String

        enum CodingKeys: String, CodingKey {
            case name = "n"
        }
    }

    private static let vowels = Set("aeiouy")

    private static let acronyms: Set<String> = ["milf", "dilf", "3d", "3p"]

    private static let words: Set<String> = ["mr", "vs"]

    static func titled(_ name: String) -> String {
        name
            .split(separator: " ", omittingEmptySubsequences: false)
            .map { word in
                word
                    .split(separator: "-", omittingEmptySubsequences: false)
                    .map(cased)
                    .joined(separator: "-")
            }
            .joined(separator: " ")
    }

    private static func cased(_ segment: Substring) -> String {
        let lowered = segment.lowercased()
        let shaped =
            (2...5).contains(segment.count)
            && segment.allSatisfy(\.isLetter)
            && !lowered.contains(where: vowels.contains)
            && !words.contains(lowered)

        if shaped || acronyms.contains(lowered) { return segment.uppercased() }
        return segment.prefix(1).uppercased() + segment.dropFirst()
    }
}
