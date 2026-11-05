//
//  DisconnectedOriginMigrationSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation
import GRDB
import Tagged

struct DisconnectedOriginMigrationSource: MigrationSource {
    let database: DatabaseClient

    func fetch() async throws -> [SourceMigrationEntry] {
        try await database.reader.read { db in
            let origins =
                try OriginRecord
                .filter(OriginRecord.Columns.sourceId == nil)
                .fetchAll(db)
            guard !origins.isEmpty else { return [] }

            let seriesIds = Set(origins.map { $0.seriesId.rawValue })
            let entries =
                try EntryView
                .filter(seriesIds.contains(EntryView.Columns.seriesId))
                .filter(EntryView.Columns.inLibrary == true)
                .fetchAll(db)
            let bySeriesId = Dictionary(uniqueKeysWithValues: entries.map { ($0.seriesId, $0) })

            let slugBySourceId = Dictionary(
                uniqueKeysWithValues: try SourceRecord.fetchAll(db).compactMap { source in
                    source.id.map { ($0, source.slug) }
                })
            var attached: [SeriesRecord.ID: Set<String>] = [:]
            let siblings =
                try OriginRecord
                .filter(seriesIds.contains(OriginRecord.Columns.seriesId))
                .fetchAll(db)
            for working in siblings {
                guard let sourceId = working.sourceId, let slug = slugBySourceId[sourceId]
                else { continue }

                attached[working.seriesId, default: []].insert(slug)
            }

            return origins.compactMap { origin -> SourceMigrationEntry? in
                guard let originId = origin.id, let entry = bySeriesId[origin.seriesId.rawValue]
                else { return nil }
                return SourceMigrationEntry(
                    id: originId,
                    seriesId: origin.seriesId,
                    title: entry.title,
                    cover: entry.cover,
                    attachedSourceSlugs: attached[origin.seriesId] ?? [],
                    coverSourceID: entry.sourceId
                )
            }
        }
    }
}
