//
//  LibrarySeries.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import Foundation
import GRDB
import Tagged

struct LibrarySeries: Sendable {
    let id: Int64
    let mangaBaka: Int64?
    let titles: [String]
    let added: Date
    let reads: [Date]
    let hidden: Bool
    let inLibrary: Bool

    static func read(from database: DatabaseClient, reads: Bool) async throws -> [LibrarySeries] {
        try await database.reader.read { try read(in: $0, reads: reads) }
    }

    static func read(in db: Database, reads: Bool) throws -> [LibrarySeries] {
        let excluded = try VisibilityGate.resolve(in: db).recommendations
        var added: [Int64: Date] = [:]
        for row in try Row.fetchAll(
            db,
            SeriesRecord.select(SeriesRecord.Columns.id, SeriesRecord.Columns.addedDate)
                .filter(SeriesRecord.Columns.inLibrary == true))
        {
            added[row[0]] = row[1]
        }
        let ids = Set(added.keys).union(excluded)
        guard !ids.isEmpty else { return [] }

        let titles = Dictionary(
            grouping: try TitleRecord.filter(ids.contains(TitleRecord.Columns.seriesId)).fetchAll(
                db),
            by: \.seriesId.rawValue)
        var links: [Int64: Int64] = [:]
        for link
            in try SeriesTrackerRecord
            .filter(SeriesTrackerRecord.Columns.tracker == Tracker.mangaBaka.rawValue)
            .filter(ids.contains(SeriesTrackerRecord.Columns.seriesId))
            .fetchAll(db)
        {
            links[link.seriesId.rawValue] = link.remoteId
        }

        var dates: [Int64: [Date]] = [:]
        if reads {
            let chapters = try Row.fetchAll(
                db,
                sql: """
                    SELECT o.\(OriginRecord.Columns.seriesId.name), c.\(ChapterRecord.Columns.lastReadDate.name)
                    FROM \(ChapterRecord.databaseTableName) c
                    JOIN \(OriginRecord.databaseTableName) o
                      ON o.\(OriginRecord.Columns.id.name) = c.\(ChapterRecord.Columns.originId.name)
                    WHERE c.\(ChapterRecord.Columns.lastReadDate.name) IS NOT NULL
                    """)
            let events = try Row.fetchAll(
                db,
                ReadingEventRecord.select(
                    ReadingEventRecord.Columns.seriesId, ReadingEventRecord.Columns.occurredDate))
            for row in chapters + events {
                let id: Int64 = row[0]
                guard ids.contains(id) else { continue }
                dates[id, default: []].append(row[1])
            }
        }

        return ids.map { id in
            LibrarySeries(
                id: id,
                mangaBaka: links[id],
                titles: titles[id]?.map(\.value) ?? [],
                added: added[id] ?? .distantPast,
                reads: dates[id] ?? [],
                hidden: excluded.contains(id),
                inLibrary: added[id] != nil)
        }
    }
}
