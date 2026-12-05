//
//  ReaderQueries.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation
import GRDB
import Tagged

enum ReaderQueries {
    struct StoredChapter: Decodable, FetchableRecord, Sendable {
        let id: Int64
        let number: Double
        let title: String
        let progress: Double
        let language: LanguageCode
        let scanlator: String
        let sourceSlug: String?
        let sourceName: String?
    }

    struct Opening: Sendable {
        let chapters: [StoredChapter]
        let opening: ReaderChapter.ID
        let orientation: Orientation
        let tags: Set<String>
        let title: String
        let completable: Bool
        let trackers: [SeriesTrackerRecord]
    }

    // MARK: Opening

    static func opening(
        for seriesId: SeriesRecord.ID,
        tapped: ChapterRecord.ID,
        in db: Database
    ) throws -> Opening {
        let chapters = try Self.chapters(for: seriesId, in: db)
        let series = try SeriesRecord.fetchOne(db, key: seriesId.rawValue)
        let tags =
            try TagRecord
            .joining(
                required: TagRecord.seriesTags
                    .filter(SeriesTagRecord.Columns.seriesId == seriesId.rawValue)
            )
            .select(TagRecord.Columns.normalizedName, as: String.self)
            .fetchSet(db)
        let title =
            try String.fetchOne(
                db,
                sql: """
                    SELECT \(EntryView.Columns.title.name)
                    FROM \(EntryView.databaseTableName)
                    WHERE \(EntryView.Columns.seriesId.name) = ?
                    """,
                arguments: [seriesId.rawValue]
            ) ?? ""
        let trackers = try trackerLinks(series: seriesId).fetchAll(db)

        return Opening(
            chapters: chapters,
            opening: try resolve(tapped, among: chapters, in: db),
            orientation: series?.orientation ?? .unknown,
            tags: tags,
            title: title,
            completable: try completable(series, in: db),
            trackers: trackers
        )
    }

    static func resolve(
        _ tapped: ChapterRecord.ID,
        among chapters: [StoredChapter],
        in db: Database
    ) throws -> ReaderChapter.ID {
        if chapters.contains(where: { $0.id == tapped.rawValue }) { return tapped.rawValue }

        let number = try Double.fetchOne(
            db,
            sql: """
                SELECT \(ChapterRecord.Columns.number.name)
                FROM \(ChapterRecord.databaseTableName)
                WHERE id = ?
                """,
            arguments: [tapped.rawValue]
        )

        guard let number else { return tapped.rawValue }
        return chapters.first { $0.number == number }?.id ?? tapped.rawValue
    }

    static func boundaries(
        across chapters: [StoredChapter]
    ) -> [ReaderChapter.ID: ReaderBoundaryInfo] {
        var result: [ReaderChapter.ID: ReaderBoundaryInfo] = [:]

        for (previous, next) in zip(chapters, chapters.dropFirst()) {
            var continuity = ReaderSeparatorModel.Continuity()
            if previous.sourceName != next.sourceName { continuity.source = next.sourceName }
            if previous.scanlator != next.scanlator { continuity.scanlator = next.scanlator }
            if previous.language != next.language { continuity.language = next.language.rawValue }

            let gap = ReaderSeparatorModel.Gap.between(previous.number, next.number)
            guard !continuity.isEmpty || gap != nil else { continue }

            result[previous.id] = ReaderBoundaryInfo(
                continuity: continuity.isEmpty ? nil : continuity,
                gap: gap
            )
        }

        return result
    }

    static func completable(_ series: SeriesRecord?, in db: Database) throws -> Bool {
        guard let series, series.status != .completed else { return false }

        let primary =
            try OriginRecord
            .filter(OriginRecord.Columns.seriesId == series.id)
            .including(optional: OriginRecord.source)
            .order(
                sql: """
                    (\(SourceRecord.databaseTableName).\(SourceRecord.Columns.id.name) IS NULL
                     OR \(SourceRecord.databaseTableName).\(SourceRecord.Columns.disabled.name) = 1) ASC,
                    \(OriginRecord.databaseTableName).\(OriginRecord.Columns.priority.name) ASC,
                    \(OriginRecord.databaseTableName).\(OriginRecord.Columns.id.name) ASC
                    """
            )
            .asRequest(of: OriginRecord.self)
            .fetchOne(db)

        let primaryMetadata = try primary?.id.flatMap { originId in
            try MetadataRecord
                .filter(MetadataRecord.Columns.originId == originId)
                .fetchOne(db)?
                .id
        }

        let ids = [series.preferredPublicationId, primaryMetadata].compactMap { $0 }
        guard !ids.isEmpty else { return false }

        return try MetadataRecord
            .filter(ids.contains(MetadataRecord.Columns.id))
            .filter(MetadataRecord.Columns.publication == Publication.Completed.rawValue)
            .fetchCount(db) > 0
    }

    // MARK: Info

    static func info(
        for seriesId: SeriesRecord.ID,
        assets: Compositor.Assets,
        in db: Database
    ) throws -> ReaderViewModel.Info? {
        guard
            let row =
                try RichfulEntryView
                .filter(RichfulEntryView.Columns.seriesId == seriesId.rawValue)
                .fetchOne(db)
        else { return nil }

        let record = try row.sourceId.flatMap { try SourceRecord.fetchOne(db, key: $0) }

        return ReaderViewModel.Info(
            title: row.title,
            cover: assets.local(for: row.path) ?? row.cover,
            referer: record?.referer,
            sourceSlug: record?.slug,
            authors: row.authors.flatMap { $0.isEmpty ? nil : $0 },
            synopsis: row.synopsis.flatMap { $0.isEmpty ? nil : $0 },
            tags: row.tags.map { $0.components(separatedBy: ", ") } ?? [],
            classification: shown(row.classification),
            publication: row.publication
        )
    }

    private static func shown(_ classification: Classification?) -> Classification? {
        #if DEBUG
            DemoMode.visibleClassification(classification)
        #else
            classification
        #endif
    }

    // MARK: Trackers

    static func trackerLinks(series seriesId: SeriesRecord.ID) -> QueryInterfaceRequest<
        SeriesTrackerRecord
    > {
        SeriesTrackerRecord.filter(SeriesTrackerRecord.Columns.seriesId == seriesId.rawValue)
    }

    // MARK: Chapters

    static func chapterJoins(ranked: Bool, enabledSources: Bool = false) -> String {
        var lines = ["FROM \(ChapterRecord.databaseTableName) c"]
        if ranked {
            lines.append("JOIN \(BestChapterView.databaseTableName) bc ON bc.chapterId = c.id")
        }
        lines.append(
            "JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)"
        )
        if ranked {
            lines.append(
                "JOIN \(ScanlatorRecord.databaseTableName) sc ON sc.id = c.\(ChapterRecord.Columns.scanlatorId.name)"
            )
        }
        var source =
            "LEFT JOIN \(SourceRecord.databaseTableName) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)"
        if enabledSources { source += " AND src.\(SourceRecord.Columns.disabled.name) = 0" }
        lines.append(source)
        return lines.joined(separator: "\n")
    }

    static func chapters(
        for seriesId: SeriesRecord.ID,
        in db: Database
    ) throws -> [StoredChapter] {
        let sql = """
            SELECT
                c.id AS id,
                c.\(ChapterRecord.Columns.number.name) AS number,
                c.\(ChapterRecord.Columns.title.name) AS title,
                c.\(ChapterRecord.Columns.progress.name) AS progress,
                c.\(ChapterRecord.Columns.language.name) AS language,
                sc.\(ScanlatorRecord.Columns.name.name) AS scanlator,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug,
                src.\(SourceRecord.Columns.name.name) AS sourceName
            \(chapterJoins(ranked: true))
            WHERE bc.seriesId = ?
              AND bc.rank = 1
              AND bc.isVisible = 1
            ORDER BY bc.number ASC
            """

        return try StoredChapter.fetchAll(db, sql: sql, arguments: [seriesId.rawValue])
    }

    static func slotRows(
        for seriesId: SeriesRecord.ID,
        in db: Database
    ) throws -> [ChapterSlot.Row] {
        let sql = """
            SELECT
                c.id AS id,
                c.\(ChapterRecord.Columns.originId.name) AS originId,
                c.\(ChapterRecord.Columns.number.name) AS number,
                c.\(ChapterRecord.Columns.title.name) AS title,
                c.\(ChapterRecord.Columns.publishedDate.name) AS publishedDate,
                c.\(ChapterRecord.Columns.progress.name) AS progress,
                c.\(ChapterRecord.Columns.language.name) AS language,
                c.\(ChapterRecord.Columns.path.name) AS path,
                c.\(ChapterRecord.Columns.slug.name) AS slug,
                o.\(OriginRecord.Columns.slug.name) AS originSlug,
                sc.\(ScanlatorRecord.Columns.name.name) AS scanlator,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug,
                src.\(SourceRecord.Columns.name.name) AS sourceName,
                src.\(SourceRecord.Columns.listURL.name) AS sourceList
            \(chapterJoins(ranked: true))
            WHERE bc.seriesId = ?
              AND bc.isVisible = 1
            ORDER BY bc.number ASC,
                     bc.languagePriority ASC,
                     bc.originPriority ASC,
                     bc.scanlatorPriority ASC,
                     bc.originId ASC,
                     bc.chapterId ASC
            """

        return try ChapterSlot.Row.fetchAll(db, sql: sql, arguments: [seriesId.rawValue])
    }
}
