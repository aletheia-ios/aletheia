//
//  MangaDexSource+Mapping.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

extension MangaDexSource {
    static func text(from map: [String: String]?) -> String? {
        guard let map, !map.isEmpty else { return nil }
        return map["en"] ?? map.sorted { $0.key < $1.key }.first?.value
    }

    private static let titlePriority = ["en", "ja-ro", "ko-ro", "zh-ro", "ja", "ko", "zh"]

    static func title(
        from primary: [String: String], falling alternates: [[String: String]]
    ) -> String {
        var pool: [String: String] = [:]
        for map in [primary] + alternates {
            for (locale, name) in map where pool[locale] == nil && !name.isEmpty {
                pool[locale] = name
            }
        }

        for locale in titlePriority {
            if let name = pool[locale] { return name }
        }

        let keys = pool.keys.sorted()
        if let romanised = keys.first(where: { $0.hasSuffix("-ro") }) { return pool[romanised]! }
        return keys.first.flatMap { pool[$0] } ?? "Untitled"
    }

    private static func coverURL(_ manga: String, _ file: String) -> URL {
        uploads
            .appendingPathComponent("covers")
            .appendingPathComponent(manga)
            .appendingPathComponent(file)
    }

    static func cover(for entry: Manga) -> URL? {
        guard
            let file = entry.relationships
                .first(where: { $0.type == "cover_art" })?
                .attributes?.fileName
        else { return nil }

        return coverURL(entry.id, file)
    }

    func coverListing(for id: String) async -> [CoverArt] {
        let items: [URLQueryItem] = [
            .init(name: "manga[]", value: id),
            .init(name: "limit", value: String(Self.coverPageLimit)),
            .init(name: "order[volume]", value: "asc"),
        ]

        let response: CoverList? = try? await network.get(url: Self.url("cover", items))
        return response?.data ?? []
    }

    static func covers(from listing: [CoverArt], for entry: Manga, language: String?)
        -> [URL]
    {
        let native = listing.filter { $0.attributes.locale == language }
        let pool = native.isEmpty ? listing : native

        var volumes: Set<Substring> = []
        var urls: [URL] = []
        for art in pool {
            let volume = art.attributes.volume ?? ""
            guard volumes.insert(volume.prefix { $0 != "." }).inserted else { continue }
            urls.append(coverURL(entry.id, art.attributes.fileName))
        }

        if let primary = cover(for: entry) {
            urls.removeAll { $0 == primary }
            urls.insert(primary, at: 0)
        }

        return Array(urls.prefix(coverLimit))
    }

    static func classification(_ rating: String?) -> Classification {
        switch rating {
        case "safe": .Safe
        case "suggestive": .Suggestive
        case "erotica", "pornographic": .Explicit
        default: .Unknown
        }
    }

    static func publication(_ status: String?) -> Publication {
        switch status {
        case "ongoing": .Ongoing
        case "completed": .Completed
        case "hiatus": .Hiatus
        case "cancelled": .Cancelled
        default: .Unknown
        }
    }

    static func date(from value: String?) -> Date {
        guard let value else { return .distantPast }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let parsed = formatter.date(from: value) { return parsed }

        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value) ?? .distantPast
    }
}
