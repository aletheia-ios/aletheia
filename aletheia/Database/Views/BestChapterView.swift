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
    let numbering: String
    let showAllChapters: Bool
    let isVisible: Bool
    let rank: Int
    let languagePriority: Int
    let originPriority: Int
    let scanlatorPriority: Int
    let originId: Int64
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
        SeriesLanguagePriorityRecord.self,
        SeriesRecord.self,
        SourceRecord.self,
    ]

    static var viewDefinition: SQLRequest<BestChapterView> {
        SQLRequest(
            sql: """
                SELECT
                    c.id as chapterId,
                    c.number,
                    c.progress,
                    o.seriesId,
                    m.numbering,
                    m.showAllChapters,
                    CASE
                        WHEN m.showAllChapters = 1 THEN 1
                        WHEN m.numbering = 'all' THEN 1
                        WHEN m.numbering = 'whole' AND c.number = CAST(c.number AS INTEGER) THEN 1
                        WHEN m.numbering = 'split' AND c.number != CAST(c.number AS INTEGER) THEN 1
                        ELSE 0
                    END as isVisible,
                    CASE WHEN NOT EXISTS (
                        SELECT 1
                        FROM \(ChapterRecord.databaseTableName) c2
                        JOIN \(OriginRecord.databaseTableName) o2 ON c2.originId = o2.id
                        LEFT JOIN \(OriginScanlatorPriorityRecord.databaseTableName) osp2
                            ON osp2.originId = o2.id
                            AND osp2.scanlatorId = c2.scanlatorId
                        LEFT JOIN \(SeriesLanguagePriorityRecord.databaseTableName) slp2
                            ON slp2.\(SeriesLanguagePriorityRecord.Columns.seriesId.name) = o2.seriesId
                            AND slp2.\(SeriesLanguagePriorityRecord.Columns.language.name) = c2.\(ChapterRecord.Columns.language.name)
                        LEFT JOIN \(SourceRecord.databaseTableName) src2 ON o2.sourceId = src2.id
                        WHERE o2.seriesId = o.seriesId
                          AND c2.number = c.number
                          AND (
                              (
                                  src2.id IS NOT NULL
                                  AND src2.\(SourceRecord.Columns.disabled.name) = 0
                                  AND src2.\(SourceRecord.Columns.installed.name) = 1
                              )
                              OR c2.\(ChapterRecord.Columns.path.name) IS NOT NULL
                          )
                          AND (
                              COALESCE(slp2.priority, 999), o2.priority,
                              COALESCE(osp2.priority, 999), o2.id, c2.id
                          ) < (
                              COALESCE(slp.priority, 999), o.priority,
                              COALESCE(osp.priority, 999), o.id, c.id
                          )
                    ) THEN 1 ELSE 2 END as rank,
                    COALESCE(slp.priority, 999) as languagePriority,
                    o.priority as originPriority,
                    COALESCE(osp.priority, 999) as scanlatorPriority,
                    o.id as originId
                FROM \(ChapterRecord.databaseTableName) c
                JOIN \(OriginRecord.databaseTableName) o ON c.originId = o.id
                LEFT JOIN \(OriginScanlatorPriorityRecord.databaseTableName) osp
                    ON osp.originId = o.id
                    AND osp.scanlatorId = c.scanlatorId
                LEFT JOIN \(SeriesLanguagePriorityRecord.databaseTableName) slp
                    ON slp.\(SeriesLanguagePriorityRecord.Columns.seriesId.name) = o.seriesId
                    AND slp.\(SeriesLanguagePriorityRecord.Columns.language.name) = c.\(ChapterRecord.Columns.language.name)
                JOIN \(SeriesRecord.databaseTableName) m ON o.seriesId = m.id
                LEFT JOIN \(SourceRecord.databaseTableName) src ON o.sourceId = src.id
                WHERE (
                    (
                        src.id IS NOT NULL
                        AND src.\(SourceRecord.Columns.disabled.name) = 0
                        AND src.\(SourceRecord.Columns.installed.name) = 1
                    )
                    OR c.\(ChapterRecord.Columns.path.name) IS NOT NULL
                )
                """)
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_chapter_best_probe",
            on: ChapterRecord.databaseTableName,
            columns: [
                ChapterRecord.Columns.originId.name,
                ChapterRecord.Columns.number.name,
                ChapterRecord.Columns.scanlatorId.name,
                ChapterRecord.Columns.language.name,
                ChapterRecord.Columns.path.name,
            ],
            ifNotExists: true
        )

        try db.create(
            index: "idx_chapter_origin_scanlator_priority",
            on: ChapterRecord.databaseTableName,
            columns: [
                ChapterRecord.Columns.originId.name,
                ChapterRecord.Columns.number.name,
                ChapterRecord.Columns.progress.name,
            ],
            ifNotExists: true
        )

        try db.create(
            index: "idx_origin_scanlator_priority_covering",
            on: OriginScanlatorPriorityRecord.databaseTableName,
            columns: [
                OriginScanlatorPriorityRecord.Columns.originId.name,
                OriginScanlatorPriorityRecord.Columns.scanlatorId.name,
                OriginScanlatorPriorityRecord.Columns.priority.name,
            ],
            ifNotExists: true
        )
    }
}
