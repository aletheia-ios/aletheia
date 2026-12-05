//
//  SourceSeriesCounts.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/9/2026.
//

import Foundation
import GRDB

enum SourceSeriesCounts {
    private struct Pair: Decodable, FetchableRecord {
        var sourceId: SourceRecord.ID?
        var seriesId: SeriesRecord.ID
    }

    static func load(from database: DatabaseClient) async -> [String: Int] {
        let counts = try? await database.reader.read { db -> [String: Int] in
            let slugs =
                try SourceRecord
                .fetchAll(db)
                .reduce(into: [SourceRecord.ID: String]()) { map, record in
                    guard let id = record.id else { return }
                    map[id] = record.slug
                }

            let pairs =
                try OriginRecord
                .joining(
                    required: OriginRecord.series
                        .filter(SeriesRecord.Columns.inLibrary == true)
                )
                .select(OriginRecord.Columns.sourceId, OriginRecord.Columns.seriesId)
                .asRequest(of: Pair.self)
                .fetchAll(db)

            var perSource: [String: Set<SeriesRecord.ID>] = [:]
            for pair in pairs {
                guard let sourceId = pair.sourceId, let slug = slugs[sourceId] else { continue }
                perSource[slug, default: []].insert(pair.seriesId)
            }

            return perSource.mapValues(\.count)
        }

        return counts ?? [:]
    }
}
