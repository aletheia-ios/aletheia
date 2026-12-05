//
//  V4Catalogue.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import Foundation
import GRDB

struct V4Catalogue: Sendable {
    static let ratings = ["safe", "suggestive", "erotica", "pornographic"]

    let reader: DatabaseQueue
    private let names: [Int: TagName]

    struct TagName: Sendable {
        let name: String
        let level: Int
    }

    init(url: URL) throws {
        var configuration = Configuration()
        configuration.readonly = true
        configuration.label = "V4Catalogue"
        reader = try DatabaseQueue(
            path: url.path(percentEncoded: false), configuration: configuration)
        names = try reader.read { db in
            Dictionary(
                try TagRow.fetchAll(db).map {
                    ($0.col, TagName(name: $0.name, level: $0.level ?? 0))
                },
                uniquingKeysWith: { first, _ in first })
        }
    }

    func tags() throws -> [String: V3Tag] {
        try reader.read { db in
            Dictionary(
                try TagRow.fetchAll(db).map { ($0.key, V3Tag(name: $0.name, genre: $0.genre)) },
                uniquingKeysWith: { first, _ in first })
        }
    }

    func recommendations(for ids: [Int32]) throws -> [Recommendation] {
        let rows = try reader.read { db in
            try SeriesRow.filter(ids.map(Int64.init).contains(SeriesRow.Columns.id)).fetchAll(db)
        }
        let byId = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byId[Int64($0)].map(card) }
    }

    func series(rows: [Int]) throws -> [Int: SeriesRow] {
        let found = try reader.read { db in
            try SeriesRow.filter(keys: rows).fetchAll(db)
        }
        return Dictionary(found.map { ($0.row, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func rows(ids: [Int64]) throws -> [Int64: Int] {
        try reader.read { db in
            let found = try Row.fetchAll(
                db,
                SeriesRow.select(SeriesRow.Columns.id, SeriesRow.Columns.row)
                    .filter(ids.contains(SeriesRow.Columns.id)))
            return Dictionary(
                found.map { ($0[0] as Int64, $0[1] as Int) },
                uniquingKeysWith: { first, _ in first })
        }
    }

    func themedRails(row: Int) throws -> [(name: String, picks: [Int])] {
        try reader.read { db in
            try ThemedRow.filter(ThemedRow.Columns.row == row).order(ThemedRow.Columns.position)
                .fetchAll(db)
                .map { ($0.name, Self.rows($0.picks)) }
        }
    }

    func card(_ series: SeriesRow) -> Recommendation {
        series.recommendation(names: names)
    }

    static func tagEntries(_ blob: Data?) -> [(column: Int, tier: Int)] {
        guard let blob else { return [] }
        let bytes = [UInt8](blob)
        return stride(from: 0, to: bytes.count - bytes.count % 3, by: 3).compactMap {
            i -> (column: Int, tier: Int)? in
            let flags = bytes[i + 2]
            guard flags & 8 == 0 else { return nil }

            let column = Int(bytes[i]) | Int(bytes[i + 1]) << 8
            return (column, Int(flags))
        }
    }

    static func displayTags(_ blob: Data?, names: [Int: TagName]) -> [String] {
        let rank = [1, 0, 2, 3, 4]

        let shown = tagEntries(blob).enumerated()
            .compactMap { index, entry in
                names[entry.column].map { name in
                    (
                        key: (rank[min(entry.tier, rank.count - 1)], -name.level, index),
                        name: name.name
                    )
                }
            }
            .sorted { $0.key < $1.key }
            .map(\.name)

        #if DEBUG
            return DemoMode.visibleTags(shown)
        #else
            return shown
        #endif
    }

    static func rows(_ blob: Data) -> [Int] {
        let bytes = [UInt8](blob)
        return stride(from: 0, to: bytes.count - bytes.count % 4, by: 4).map { i -> Int in
            let low = Int(bytes[i]) | Int(bytes[i + 1]) << 8
            let high = Int(bytes[i + 2]) << 16 | Int(bytes[i + 3]) << 24
            return low | high
        }
    }
}

extension V4Catalogue {
    struct TagRow: Decodable, FetchableRecord, TableRecord {
        static let databaseTableName = "tags"

        let col: Int
        let key: String
        let name: String
        let genre: Bool
        let level: Int?
    }

    struct ThemedRow: Decodable, FetchableRecord, TableRecord {
        static let databaseTableName = "themed_rails"

        let row: Int
        let position: Int
        let name: String
        let picks: Data

        enum Columns {
            static let row = Column(CodingKeys.row)
            static let position = Column(CodingKeys.position)
        }
    }

    struct SeriesRow: Decodable, FetchableRecord, TableRecord, Sendable {
        static let databaseTableName = "series"

        let row: Int
        let id: Int64
        let title: String
        let year: Int?
        let type: String?
        let rating: String?
        let status: String?
        let synopsis: String?
        let coverUrl: String?
        let tags: Data?
        let creators: String?

        enum CodingKeys: String, CodingKey {
            case row, id, title, year, type, rating, status, synopsis, tags, creators
            case coverUrl = "cover_url"
        }

        enum Columns {
            static let row = Column(CodingKeys.row)
            static let id = Column(CodingKeys.id)
        }

        var ratingIndex: Int { V4Catalogue.ratings.firstIndex(of: rating ?? "") ?? 0 }

        func recommendation(names: [Int: TagName]) -> Recommendation {
            Recommendation(
                id: Int32(id),
                title: title,
                cover: coverUrl.flatMap(URL.init(string:)),
                synopsis: synopsis.flatMap { $0.isEmpty ? nil : $0 },
                tags: V4Catalogue.displayTags(tags, names: names),
                creators: V3Display.SeriesRow.list(creators),
                type: type.flatMap(CatalogType.init(rawValue:)) ?? .other,
                classification: V3Display.SeriesRow.classification(rating),
                publication: V3Display.SeriesRow.publication(status),
                year: year)
        }
    }
}
