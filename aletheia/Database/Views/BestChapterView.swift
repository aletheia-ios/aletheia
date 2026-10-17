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
        ChapterRankRecord.self,
        ChapterRecord.self,
        SeriesRecord.self,
    ]

    static var viewDefinition: SQLRequest<BestChapterView> {
        let rank = ChapterRankRecord.Columns.self
        return SQLRequest(
            sql: """
                SELECT
                    r.\(rank.chapterId.name) as chapterId,
                    r.\(rank.number.name) as number,
                    c.\(ChapterRecord.Columns.progress.name) as progress,
                    r.\(rank.seriesId.name) as seriesId,
                    m.numbering,
                    m.showAllChapters,
                    CASE
                        WHEN m.showAllChapters = 1 THEN 1
                        WHEN m.numbering = 'all' THEN 1
                        WHEN m.numbering = 'whole' AND r.number = CAST(r.number AS INTEGER) THEN 1
                        WHEN m.numbering = 'split' AND r.number != CAST(r.number AS INTEGER) THEN 1
                        ELSE 0
                    END as isVisible,
                    r.\(rank.rank.name) as rank,
                    r.\(rank.languagePriority.name) as languagePriority,
                    r.\(rank.originPriority.name) as originPriority,
                    r.\(rank.scanlatorPriority.name) as scanlatorPriority,
                    r.\(rank.originId.name) as originId
                FROM \(ChapterRankRecord.databaseTableName) r
                JOIN \(ChapterRecord.databaseTableName) c ON c.id = r.\(rank.chapterId.name)
                JOIN \(SeriesRecord.databaseTableName) m ON m.id = r.\(rank.seriesId.name)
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
