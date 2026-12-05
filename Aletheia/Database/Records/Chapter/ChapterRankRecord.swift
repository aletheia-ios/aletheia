//
//  ChapterRankRecord.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/10/2026.
//

import Foundation
import GRDB
import Tagged

struct ChapterRankRecord: Codable, DatabaseRecord {
    typealias ID = ChapterRecord.ID

    let chapterId: ChapterRecord.ID
    let seriesId: SeriesRecord.ID
    let number: Double
    let languagePriority: Int
    let originPriority: Int
    let scanlatorPriority: Int
    let originId: OriginRecord.ID
    let rank: Int

    var id: ID? { chapterId }
}

extension ChapterRankRecord {
    static var databaseTableName: String {
        "chapter_rank"
    }

    enum Columns {
        static let chapterId = Column(CodingKeys.chapterId)
        static let seriesId = Column(CodingKeys.seriesId)
        static let number = Column(CodingKeys.number)
        static let languagePriority = Column(CodingKeys.languagePriority)
        static let originPriority = Column(CodingKeys.originPriority)
        static let scanlatorPriority = Column(CodingKeys.scanlatorPriority)
        static let originId = Column(CodingKeys.originId)
        static let rank = Column(CodingKeys.rank)
    }

    static func createTable(db: Database) throws {
        try db.create(table: databaseTableName, options: [.ifNotExists]) { t in
            t.primaryKey(Columns.chapterId.name, .integer)
                .references(ChapterRecord.databaseTableName, onDelete: .cascade)

            t.column(Columns.seriesId.name, .integer).notNull()
            t.column(Columns.number.name, .real).notNull()
            t.column(Columns.languagePriority.name, .integer).notNull()
            t.column(Columns.originPriority.name, .integer).notNull()
            t.column(Columns.scanlatorPriority.name, .integer).notNull()
            t.column(Columns.originId.name, .integer).notNull()
            t.column(Columns.rank.name, .integer).notNull()
        }
    }

    static func createIndexes(db: Database) throws {
        try db.create(
            index: "idx_chapter_rank_group", on: databaseTableName,
            columns: [Columns.seriesId.name, Columns.number.name], ifNotExists: true)
        try db.create(
            index: "idx_chapter_rank_rank", on: databaseTableName,
            columns: [Columns.seriesId.name, Columns.rank.name], ifNotExists: true)
    }
}

extension ChapterRankRecord {
    private enum Rank {
        static let best = 1
        static let other = 2
        static let unranked = 999
    }

    private static let table = databaseTableName
    private static let chapter = ChapterRecord.databaseTableName
    private static let origin = OriginRecord.databaseTableName
    private static let source = SourceRecord.databaseTableName
    private static let scanlatorPriority = OriginScanlatorPriorityRecord.databaseTableName
    private static let languagePriority = SeriesLanguagePriorityRecord.databaseTableName

    private static func insert(where scope: String) -> String {
        """
        INSERT INTO \(table) (
            \(Columns.chapterId.name), \(Columns.seriesId.name), \(Columns.number.name),
            \(Columns.languagePriority.name), \(Columns.originPriority.name),
            \(Columns.scanlatorPriority.name), \(Columns.originId.name), \(Columns.rank.name))
        SELECT
            c.id, o.\(OriginRecord.Columns.seriesId.name), c.\(ChapterRecord.Columns.number.name),
            COALESCE(slp.\(SeriesLanguagePriorityRecord.Columns.priority.name), \(Rank.unranked)),
            o.\(OriginRecord.Columns.priority.name),
            COALESCE(osp.\(OriginScanlatorPriorityRecord.Columns.priority.name), \(Rank.unranked)),
            o.id, \(Rank.other)
        FROM \(chapter) c
        JOIN \(origin) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
        LEFT JOIN \(scanlatorPriority) osp
            ON osp.\(OriginScanlatorPriorityRecord.Columns.originId.name) = o.id
            AND osp.\(OriginScanlatorPriorityRecord.Columns.scanlatorId.name) = c.\(ChapterRecord.Columns.scanlatorId.name)
        LEFT JOIN \(languagePriority) slp
            ON slp.\(SeriesLanguagePriorityRecord.Columns.seriesId.name) = o.\(OriginRecord.Columns.seriesId.name)
            AND slp.\(SeriesLanguagePriorityRecord.Columns.language.name) = c.\(ChapterRecord.Columns.language.name)
        LEFT JOIN \(source) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)
        WHERE (
            (
                src.id IS NOT NULL
                AND src.\(SourceRecord.Columns.disabled.name) = 0
                AND src.\(SourceRecord.Columns.installed.name) = 1
            )
            OR c.\(ChapterRecord.Columns.path.name) IS NOT NULL
        )
        AND \(scope);
        """
    }

    private static func rerank(where scope: String) -> String {
        let order = [
            Columns.languagePriority, Columns.originPriority, Columns.scanlatorPriority,
            Columns.originId, Columns.chapterId,
        ].map(\.name)
        return """
            UPDATE \(table) SET \(Columns.rank.name) = CASE WHEN EXISTS (
                SELECT 1 FROM \(table) better
                WHERE better.\(Columns.seriesId.name) = \(table).\(Columns.seriesId.name)
                  AND better.\(Columns.number.name) = \(table).\(Columns.number.name)
                  AND (\(order.map { "better.\($0)" }.joined(separator: ", ")))
                    < (\(order.map { "\(table).\($0)" }.joined(separator: ", ")))
            ) THEN \(Rank.other) ELSE \(Rank.best) END
            WHERE \(scope);
            """
    }

    private static func rerank(series: String, number: String) -> String {
        rerank(where: "\(Columns.seriesId.name) = \(series) AND \(Columns.number.name) = \(number)")
    }

    private static func rebuild(series: String) -> String {
        """
        DELETE FROM \(table) WHERE \(Columns.seriesId.name) IN (\(series));
        \(insert(where: "o.\(OriginRecord.Columns.seriesId.name) IN (\(series))"))
        \(rerank(where: "\(Columns.seriesId.name) IN (\(series))"))
        """
    }

    private static func seriesOf(origin row: String) -> String {
        "(SELECT \(OriginRecord.Columns.seriesId.name) FROM \(origin) WHERE id = \(row))"
    }

    private static func changed(_ columns: [Column]) -> String {
        columns.map { "OLD.\($0.name) IS NOT NEW.\($0.name)" }.joined(separator: " OR ")
    }

    static func refill(db: Database) throws {
        try db.execute(
            sql: """
                DELETE FROM \(table);
                \(insert(where: "1"))
                \(rerank(where: "1"))
                """)
    }

    static func createTriggers(db: Database) throws {
        let chapterColumns = [
            ChapterRecord.Columns.number, ChapterRecord.Columns.path,
            ChapterRecord.Columns.originId,
            ChapterRecord.Columns.scanlatorId, ChapterRecord.Columns.language,
        ]
        let originColumns = [
            OriginRecord.Columns.priority, OriginRecord.Columns.sourceId,
            OriginRecord.Columns.seriesId,
        ]
        let sourceColumns = [SourceRecord.Columns.disabled, SourceRecord.Columns.installed]
        let scanlatorPriorityOrigin = OriginScanlatorPriorityRecord.Columns.originId.name
        let languagePrioritySeries = SeriesLanguagePriorityRecord.Columns.seriesId.name

        let triggers: [(name: String, event: String, body: String)] = [
            (
                "chapter_ai", "AFTER INSERT ON \(chapter)",
                """
                \(insert(where: "c.id = NEW.id"))
                \(rerank(series: seriesOf(origin: "NEW.\(ChapterRecord.Columns.originId.name)"), number: "NEW.\(ChapterRecord.Columns.number.name)"))
                """
            ),
            (
                "chapter_au",
                "AFTER UPDATE OF \(chapterColumns.map(\.name).joined(separator: ", ")) ON \(chapter) WHEN \(changed(chapterColumns))",
                """
                DELETE FROM \(table) WHERE \(Columns.chapterId.name) = OLD.id;
                \(insert(where: "c.id = NEW.id"))
                \(rerank(series: seriesOf(origin: "OLD.\(ChapterRecord.Columns.originId.name)"), number: "OLD.\(ChapterRecord.Columns.number.name)"))
                \(rerank(series: seriesOf(origin: "NEW.\(ChapterRecord.Columns.originId.name)"), number: "NEW.\(ChapterRecord.Columns.number.name)"))
                """
            ),
            (
                "chapter_ad", "AFTER DELETE ON \(chapter)",
                """
                DELETE FROM \(table) WHERE \(Columns.chapterId.name) = OLD.id;
                \(rerank(series: seriesOf(origin: "OLD.\(ChapterRecord.Columns.originId.name)"), number: "OLD.\(ChapterRecord.Columns.number.name)"))
                """
            ),
            (
                "origin_au",
                "AFTER UPDATE OF \(originColumns.map(\.name).joined(separator: ", ")) ON \(origin) WHEN \(changed(originColumns))",
                rebuild(
                    series:
                        "OLD.\(OriginRecord.Columns.seriesId.name), NEW.\(OriginRecord.Columns.seriesId.name)"
                )
            ),
            (
                "origin_ad", "AFTER DELETE ON \(origin)",
                rerank(
                    where: "\(Columns.seriesId.name) = OLD.\(OriginRecord.Columns.seriesId.name)")
            ),
            (
                "source_au",
                "AFTER UPDATE OF \(sourceColumns.map(\.name).joined(separator: ", ")) ON \(source) WHEN \(changed(sourceColumns))",
                rebuild(
                    series: """
                        SELECT \(OriginRecord.Columns.seriesId.name) FROM \(origin)
                        WHERE \(OriginRecord.Columns.sourceId.name) = NEW.id
                        """)
            ),
            (
                "scanlator_priority_ai", "AFTER INSERT ON \(scanlatorPriority)",
                rebuild(series: seriesOf(origin: "NEW.\(scanlatorPriorityOrigin)"))
            ),
            (
                "scanlator_priority_au", "AFTER UPDATE ON \(scanlatorPriority)",
                rebuild(
                    series:
                        "\(seriesOf(origin: "OLD.\(scanlatorPriorityOrigin)")), \(seriesOf(origin: "NEW.\(scanlatorPriorityOrigin)"))"
                )
            ),
            (
                "scanlator_priority_ad", "AFTER DELETE ON \(scanlatorPriority)",
                rebuild(series: seriesOf(origin: "OLD.\(scanlatorPriorityOrigin)"))
            ),
            (
                "language_priority_ai", "AFTER INSERT ON \(languagePriority)",
                rebuild(series: "NEW.\(languagePrioritySeries)")
            ),
            (
                "language_priority_au", "AFTER UPDATE ON \(languagePriority)",
                rebuild(series: "OLD.\(languagePrioritySeries), NEW.\(languagePrioritySeries)")
            ),
            (
                "language_priority_ad", "AFTER DELETE ON \(languagePriority)",
                rebuild(series: "OLD.\(languagePrioritySeries)")
            ),
        ]

        for trigger in triggers {
            try db.execute(
                sql: """
                    CREATE TRIGGER IF NOT EXISTS \(table)_\(trigger.name)
                    \(trigger.event)
                    BEGIN
                    \(trigger.body)
                    END
                    """)
        }
    }

    #if DEBUG
        static let triggerNames: Set<String> = [
            "chapter_ai", "chapter_au", "chapter_ad", "origin_au", "origin_ad", "source_au",
            "scanlator_priority_ai", "scanlator_priority_au", "scanlator_priority_ad",
            "language_priority_ai", "language_priority_au", "language_priority_ad",
        ].reduce(into: []) { $0.insert("\(databaseTableName)_\($1)") }

        static func missingTriggers(in db: Database) throws -> [String] {
            let present = try Set(
                String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'trigger'"))
            return triggerNames.subtracting(present).sorted()
        }

        static func verifyTriggers(db: Database) throws {
            let missing = try missingTriggers(in: db)
            guard missing.isEmpty else {
                let names = missing.joined(separator: ", ")
                AppLog.shared.log(
                    "chapter rank triggers missing - \(names)", level: .error, category: .library)
                assertionFailure(
                    "chapter_rank is missing \(names) - best_chapter will keep a stale ranking. a table "
                        + "rebuild drops the triggers attached to it; recreate them in the same migration"
                )
                return
            }
        }
    #endif
}
