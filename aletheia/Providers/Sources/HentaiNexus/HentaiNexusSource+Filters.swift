//
//  HentaiNexusSource+Filters.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation
import SwiftSoup

extension HentaiNexusSource {
    func html(at url: URL) async throws -> String {
        let data = try await network.get(
            url: url, headers: ["Referer": descriptor.referer.absoluteString])
        return String(decoding: data, as: UTF8.self)
    }

    static let filters: [SourceFilter] = {
        let vocabulary = load("hentainexus-tags")
        let namespaces: [(scope: String, name: String)] = [
            ("tag", "Tags"),
            ("artist", "Artists"),
            ("circle", "Circles"),
            ("parody", "Parodies"),
            ("magazine", "Magazines"),
            ("publisher", "Publishers"),
            ("event", "Events"),
        ]

        return namespaces.map { scope, name in
            let options = (vocabulary[scope] ?? []).map {
                SourceFilter.Option(id: $0.name, name: $0.name.localizedCapitalized)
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

    private struct Entry: Decodable {
        let name: String

        enum CodingKeys: String, CodingKey {
            case name = "n"
        }
    }
}
