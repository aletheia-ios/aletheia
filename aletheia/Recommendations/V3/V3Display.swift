//
//  V3Display.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation
import GRDB

struct V3Display: Sendable {
    let reader: DatabaseQueue

    init(url: URL) throws {
        var configuration = Configuration()
        configuration.readonly = true
        configuration.label = "V3Display"
        reader = try DatabaseQueue(
            path: url.path(percentEncoded: false), configuration: configuration)
    }

    func tags() throws -> [String: V3Tag] {
        try reader.read { db in
            let rows = try TagRow.fetchAll(db)
            return Dictionary(
                rows.map { ($0.key, V3Tag(name: $0.name, genre: $0.genre)) },
                uniquingKeysWith: { first, _ in first })
        }
    }

    func recommendations(for ids: [Int32]) throws -> [Recommendation] {
        let rows = try reader.read { db in
            try SeriesRow.fetchAll(db, keys: ids.map { Int64($0) })
        }
        let byId = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byId[Int64($0)]?.recommendation }
    }
}

extension V3Display {
    struct TagRow: Decodable, FetchableRecord, TableRecord {
        static let databaseTableName = "tags"

        let key: String
        let name: String
        let genre: Bool
    }

    struct SeriesRow: Decodable, FetchableRecord, TableRecord {
        static let databaseTableName = "series"

        let id: Int64
        let title: String
        let year: Int?
        let type: String?
        let rating: String?
        let status: String?
        let synopsis: String?
        let coverUrl: String?
        let tags: String?
        let creators: String?

        enum CodingKeys: String, CodingKey {
            case id, title, year, type, rating, status, synopsis, tags, creators
            case coverUrl = "cover_url"
        }

        var recommendation: Recommendation {
            Recommendation(
                id: Int32(id),
                title: title,
                cover: coverUrl.flatMap(URL.init(string:)),
                synopsis: synopsis.flatMap { $0.isEmpty ? nil : $0 },
                tags: Self.list(tags),
                creators: Self.list(creators),
                type: type.flatMap(CatalogType.init(rawValue:)) ?? .other,
                classification: Self.classification(rating),
                publication: Self.publication(status),
                year: year)
        }

        private static func list(_ json: String?) -> [String] {
            guard let data = json?.data(using: .utf8) else { return [] }
            return (try? JSONDecoder().decode([String].self, from: data)) ?? []
        }

        private static func classification(_ rating: String?) -> Classification {
            switch rating {
            case "safe": .Safe
            case "suggestive": .Suggestive
            case "erotica", "pornographic": .Explicit
            default: .Unknown
            }
        }

        private static func publication(_ status: String?) -> Publication {
            switch status {
            case "releasing", "upcoming": .Ongoing
            case "completed": .Completed
            case "hiatus": .Hiatus
            case "cancelled": .Cancelled
            default: .Unknown
            }
        }
    }
}
