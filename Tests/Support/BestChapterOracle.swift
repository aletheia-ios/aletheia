//
//  BestChapterOracle.swift
//  Tests
//
//  Created by Angelo Carasig on 17/10/2026.
//

import GRDB

enum BestChapterOracle {
    private static let viewName = "best_chapter_oracle"

    static let definition = """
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
                FROM chapter c2
                JOIN origin o2 ON c2.originId = o2.id
                LEFT JOIN origin_scanlator_priority osp2
                    ON osp2.originId = o2.id AND osp2.scanlatorId = c2.scanlatorId
                LEFT JOIN series_language_priority slp2
                    ON slp2.seriesId = o2.seriesId AND slp2.language = c2.language
                LEFT JOIN source src2 ON o2.sourceId = src2.id
                WHERE o2.seriesId = o.seriesId
                  AND c2.number = c.number
                  AND ((src2.id IS NOT NULL AND src2.disabled = 0 AND src2.installed = 1)
                       OR c2.path IS NOT NULL)
                  AND (COALESCE(slp2.priority, 999), o2.priority, COALESCE(osp2.priority, 999), o2.id, c2.id)
                    < (COALESCE(slp.priority, 999), o.priority, COALESCE(osp.priority, 999), o.id, c.id)
            ) THEN 1 ELSE 2 END as rank,
            COALESCE(slp.priority, 999) as languagePriority,
            o.priority as originPriority,
            COALESCE(osp.priority, 999) as scanlatorPriority,
            o.id as originId
        FROM chapter c
        JOIN origin o ON c.originId = o.id
        LEFT JOIN origin_scanlator_priority osp
            ON osp.originId = o.id AND osp.scanlatorId = c.scanlatorId
        LEFT JOIN series_language_priority slp
            ON slp.seriesId = o.seriesId AND slp.language = c.language
        JOIN series m ON o.seriesId = m.id
        LEFT JOIN source src ON o.sourceId = src.id
        WHERE (src.id IS NOT NULL AND src.disabled = 0 AND src.installed = 1) OR c.path IS NOT NULL
        """

    private static let columns = """
        chapterId, number, progress, seriesId, numbering, showAllChapters, isVisible, rank,
        languagePriority, originPriority, scanlatorPriority, originId
        """

    static func mismatches(in db: Database) throws -> [String] {
        let missing = try Row.fetchAll(
            db,
            sql: """
                WITH \(viewName) AS (\(definition))
                SELECT \(columns) FROM \(viewName)
                EXCEPT SELECT \(columns) FROM best_chapter
                """)
        let extra = try Row.fetchAll(
            db,
            sql: """
                WITH \(viewName) AS (\(definition))
                SELECT \(columns) FROM best_chapter
                EXCEPT SELECT \(columns) FROM \(viewName)
                """)
        return missing.map { "expected \($0)" } + extra.map { "stored \($0)" }
    }

    static func rowCount(in db: Database) throws -> Int {
        try Int.fetchOne(
            db, sql: "WITH \(viewName) AS (\(definition)) SELECT COUNT(*) FROM \(viewName)") ?? 0
    }
}
