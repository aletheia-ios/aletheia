//
//  DetailsStored.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing
@testable import aletheia

extension Seed {
    static func registry(_ client: DatabaseClient) -> Compositor.Registry {
        Compositor.Registry(sources: [], database: client)
    }

    static func stored(
        _ id: SeriesRecord.ID,
        registry: Compositor.Registry,
        in db: Database
    ) throws -> DetailsComposer.Stored {
        let series = try #require(try SeriesRecord.fetchOne(db, key: id.rawValue))
        let entry = try #require(
            try RichfulEntryView.filter(RichfulEntryView.Columns.seriesId == id.rawValue).fetchOne(db))

        return DetailsComposer.Stored(
            series: series,
            entry: entry,
            chapters: DetailsComposer.Chapters.display(
                try DetailsComposer.Chapters.rows(for: id, in: db), registry: registry),
            origins: try DetailsComposer.origins(for: id, in: db),
            suppliers: try DetailsComposer.suppliers(for: id, in: db),
            covers: try DetailsComposer.covers(for: id, in: db),
            titles: try DetailsComposer.titles(for: id, in: db),
            collections: try DetailsComposer.collections(for: id, in: db),
            trackers: try SeriesTrackerRecord.filter(SeriesTrackerRecord.Columns.seriesId == id.rawValue)
                .fetchAll(db),
            furthest: try SeriesTrackerRecord.furthest(for: id, in: db),
            duplicates: try DetailsComposer.Identity.definite(for: id, in: db).count
        )
    }
}
