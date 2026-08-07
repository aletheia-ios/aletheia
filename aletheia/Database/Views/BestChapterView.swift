//
//  BestChapterView.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import GRDB

internal struct BestChapterView: ViewRecord {
    let chapterId: Int64
    let number: Double
    let progress: Double
    let seriesId: Int64
    let showHalfChapters: Bool
    let showAllChapters: Bool
    let isVisible: Bool
    let rank: Int
}

// MARK: - ViewRecord

extension BestChapterView {
    static var databaseTableName: String {
        "best_chapter"
    }

    static let dependsOn: [any DatabaseRecord.Type] = [
        ChapterRecord.self,
        OriginRecord.self,
        OriginScanlatorPriorityRecord.self,
        SeriesRecord.self,
        SourceRecord.self
    ]

    static var viewDefinition: SQLRequest<BestChapterView> {
        SQLRequest(sql: """
            SELECT
                c.id as chapterId,
                c.number,
                c.progress,
                o.seriesId,
                m.showHalfChapters,
                m.showAllChapters,
                CASE
                    WHEN m.showAllChapters = 1 THEN 1
                    WHEN m.showHalfChapters = 1 THEN 1
                    WHEN c.number = CAST(c.number AS INTEGER) THEN 1
                    ELSE 0
                END as isVisible,
                ROW_NUMBER() OVER (
                    PARTITION BY o.seriesId, c.number
                    ORDER BY
                        o.priority ASC,
                        COALESCE(osp.priority, 999) ASC,
                        o.id ASC,
                        c.id ASC
                ) as rank
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(OriginRecord.databaseTableName) o ON c.originId = o.id
            LEFT JOIN \(OriginScanlatorPriorityRecord.databaseTableName) osp
                ON osp.originId = o.id
                AND osp.scanlatorId = c.scanlatorId
            JOIN \(SeriesRecord.databaseTableName) m ON o.seriesId = m.id
            JOIN \(SourceRecord.databaseTableName) src ON o.sourceId = src.id
            WHERE src.\(SourceRecord.Columns.disabled.name) = 0
              AND src.\(SourceRecord.Columns.installed.name) = 1
            """)
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_chapter_origin_scanlator_priority",
            on: ChapterRecord.databaseTableName,
            columns: [
                ChapterRecord.Columns.originId.name,
                ChapterRecord.Columns.number.name,
                ChapterRecord.Columns.progress.name
            ],
            ifNotExists: true
        )

        try db.create(
            index: "idx_origin_scanlator_priority_covering",
            on: OriginScanlatorPriorityRecord.databaseTableName,
            columns: [
                OriginScanlatorPriorityRecord.Columns.originId.name,
                OriginScanlatorPriorityRecord.Columns.scanlatorId.name,
                OriginScanlatorPriorityRecord.Columns.priority.name
            ],
            ifNotExists: true
        )
    }
}
