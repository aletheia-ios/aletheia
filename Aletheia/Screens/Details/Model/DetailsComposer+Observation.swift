//
//  DetailsComposer+Observation.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/8/2026.
//

import Foundation
import GRDB
import Tagged

extension DetailsComposer {
    struct Stored: Sendable {
        let series: SeriesRecord
        let entry: RichfulEntryView
        let chapters: [Chapters.Row]
        let origins: [Origin]
        let suppliers: [Supplier]
        let covers: [Cover]
        let titles: [Title]
        let collections: [Collection]
        let trackers: [SeriesTrackerRecord]
        let furthest: Int
        let duplicates: Int
        let history: History
    }
}

extension DetailsComposer.Stored {
    static func renders(same lhs: Self?, to rhs: Self?) -> Bool {
        guard let lhs, let rhs else { return (lhs == nil) == (rhs == nil) }

        let series: Bool =
            lhs.series.status == rhs.series.status
            && lhs.series.inLibrary == rhs.series.inLibrary
            && lhs.series.orientation == rhs.series.orientation
            && lhs.series.showAllChapters == rhs.series.showAllChapters
        guard series else { return false }

        let preferences: Bool =
            lhs.series.numbering == rhs.series.numbering
            && lhs.series.chapterSort == rhs.series.chapterSort
            && lhs.series.preferredTitleId == rhs.series.preferredTitleId
            && lhs.series.preferredCoverId == rhs.series.preferredCoverId
            && lhs.series.preferredSynopsisId == rhs.series.preferredSynopsisId
        guard preferences else { return false }

        let identity: Bool =
            lhs.entry.title == rhs.entry.title
            && lhs.entry.cover == rhs.entry.cover
            && lhs.entry.path == rhs.entry.path
            && lhs.entry.synopsis == rhs.entry.synopsis
            && lhs.entry.authors == rhs.entry.authors
            && lhs.entry.tags == rhs.entry.tags
        guard identity else { return false }

        let progress: Bool =
            lhs.entry.classification == rhs.entry.classification
            && lhs.entry.publication == rhs.entry.publication
            && lhs.entry.lastReadDate == rhs.entry.lastReadDate
            && lhs.entry.readChapterCount == rhs.entry.readChapterCount
            && lhs.entry.totalChapterCount == rhs.entry.totalChapterCount
        guard progress else { return false }

        let pools: Bool =
            lhs.origins == rhs.origins
            && lhs.covers.map(\.id) == rhs.covers.map(\.id)
            && lhs.titles.map(\.id) == rhs.titles.map(\.id)
            && lhs.collections.map(\.id) == rhs.collections.map(\.id)
            && lhs.collections.map(\.contains) == rhs.collections.map(\.contains)
        guard pools else { return false }

        let trackers: Bool =
            lhs.trackers.map(\.tracker) == rhs.trackers.map(\.tracker)
            && lhs.trackers.map(\.remoteProgress) == rhs.trackers.map(\.remoteProgress)
            && lhs.trackers.map(\.remoteStatus) == rhs.trackers.map(\.remoteStatus)
            && lhs.trackers.map(\.remoteTitle) == rhs.trackers.map(\.remoteTitle)
            && lhs.trackers.map(\.totalChapters) == rhs.trackers.map(\.totalChapters)
        guard trackers else { return false }

        let sync: Bool =
            lhs.trackers.map(\.isDirty) == rhs.trackers.map(\.isDirty)
            && lhs.trackers.map(\.syncError) == rhs.trackers.map(\.syncError)
            && lhs.trackers.map(\.syncedDate) == rhs.trackers.map(\.syncedDate)
        guard sync else { return false }

        return lhs.chapters == rhs.chapters && lhs.furthest == rhs.furthest
            && lhs.duplicates == rhs.duplicates && lhs.history == rhs.history
    }
}

extension DetailsComposer.Stored {
    struct Origin: Decodable, FetchableRecord, Sendable, Equatable {
        let id: Int64
        let slug: String
        let url: String
        let priority: Int
        let chapterCount: Int
        let chaptersFetchedDate: Date
        let metadataFetchedDate: Date?
        let fetchAttemptedDate: Date
        let fetchError: String?
        let sourceSlug: String?
        let sourceName: String?
        let sourceBaseURL: URL?
        let sourceReferer: URL?
        let sourceListURL: URL?
        let disconnected: Bool
        let disabled: Bool
        let installed: Bool
    }

    struct Supplier: Decodable, FetchableRecord, Sendable {
        let id: Int64
        let synopsis: String
        let classification: Classification
        let publication: Publication
        let isSynopsis: Bool
        let isClassification: Bool
        let isPublication: Bool
        let sourceSlug: String?
        let sourceName: String?
        let tracker: Tracker?
        let detached: Bool
    }

    struct Collection: Decodable, FetchableRecord, Sendable {
        let id: Int64
        let name: String
        let count: Int
        let contains: Bool
    }

    struct Title: Decodable, FetchableRecord, Sendable {
        let id: Int64
        let value: String
        let sourceSlug: String?
        let sourceName: String?
        let tracker: Tracker?
        let isPreferred: Bool
    }

    struct Cover: Decodable, FetchableRecord, Sendable {
        let id: Int64
        let url: URL
        let path: String?
        let sourceSlug: String?
        let sourceName: String?
        let tracker: Tracker?
        let isPreferred: Bool
    }

    struct History: Sendable, Equatable {
        let panels: Int
        let panelChapter: Double?
        let sessions: Int
        let seconds: Int
        let firstRead: Date?
        let finished: Date?
        let rereads: Int
    }
}

extension DetailsComposer {
    func observe(_ id: SeriesRecord.ID) {
        seriesId = id
        failure = nil
        stream?.cancel()

        #if DEBUG
        if DemoMode.holds("details") { return }
        #endif

        stream = Task { [weak self, database, registry] in
            let observation = ValueObservation.trackingConstantRegion { db -> Stored? in
                let series = try SeriesRecord.fetchOne(db, key: id.rawValue)
                let entry =
                    try RichfulEntryView
                    .filter(RichfulEntryView.Columns.seriesId == id.rawValue)
                    .fetchOne(db)

                let chapters = Chapters.display(
                    try Chapters.rows(for: id, in: db), registry: registry)

                let collections = try Self.collections(for: id, in: db)
                let origins = try Self.origins(for: id, in: db)
                let suppliers = try Self.suppliers(for: id, in: db)
                let covers = try Self.covers(for: id, in: db)
                let titles = try Self.titles(for: id, in: db)
                let trackers =
                    try SeriesTrackerRecord
                    .filter(SeriesTrackerRecord.Columns.seriesId == id.rawValue)
                    .fetchAll(db)
                let furthest = try SeriesTrackerRecord.furthest(for: id, in: db)
                let duplicates = try Identity.definite(for: id, in: db).count
                let history = try Self.history(for: id, in: db)

                guard let series, let entry else { return nil }

                return Stored(
                    series: series,
                    entry: entry,
                    chapters: chapters,
                    origins: origins,
                    suppliers: suppliers,
                    covers: covers,
                    titles: titles,
                    collections: collections,
                    trackers: trackers,
                    furthest: furthest,
                    duplicates: duplicates,
                    history: history
                )
            }

            do {
                for try await stored in observation
                    .removeDuplicates(by: Stored.renders(same: to:))
                    .values(in: database.reader)
                {
                    guard let self, !Task.isCancelled else { break }
                    guard let stored else {
                        if self.seriesId == id {
                            self.failure = Failure(
                                title: "Series Removed",
                                message: "This series is no longer on this device.",
                                isRetryable: false
                            )
                        }
                        continue
                    }

                    self.apply(stored)
                }
            } catch {
                AppLog.shared.log(
                    "observation failed - \(error)", level: .error, category: .details)
            }
        }
    }

    func apply(_ stored: Stored) {
        series.apply(stored)
        library.apply(stored)
        chapters.apply(stored)
        sources.apply(stored)
        tracking.apply(stored)
        identity.apply(stored)
        refresh.apply(stored)
        recommendations.apply(stored)
        cadence.apply(stored)

        if !applied { applied = true }

        refresh.adopt()
        refresh.prime()
    }

    func resolve() async {
        #if DEBUG
        let hidden = DemoMode.holds("details-no-source")
        #else
        let hidden = false
        #endif

        guard let opener, let stub, !hidden else {
            failure = Failure(
                title: "Source Unavailable",
                message: "No installed source can open this series.",
                isRetryable: false
            )
            return
        }

        let match = try? await database.reader.read { db in
            try SeriesRecord.match(stub, from: opener.descriptor.slug, in: db)
        }

        held = match?.existing

        #if DEBUG
        if DemoMode.holds("details-disambiguate"),
            let ids = try? await database.reader.read({ db in
                try Int64.fetchAll(db, sql: "SELECT id FROM series ORDER BY id LIMIT 2")
            }).map({ SeriesRecord.ID(rawValue: $0) })
        {
            if await !identity.load(ids) { await settle() }
            return
        }
        #endif

        switch match?.outcome {
        case .inLibrary(let id):
            observe(id)

        case .candidates(let ids):
            if await !identity.load(ids) { await settle() }

        case .unmatched, nil:
            await settle()
        }
    }

    func settle() async {
        guard let opener, let stub else {
            failure = Failure(
                title: "Source Unavailable",
                message: "No installed source can open this series.",
                isRetryable: false
            )
            return
        }

        if let held {
            observe(held)
        } else {
            await store(into: nil, opener: opener, stub: stub)
        }
    }

    func store(
        into existing: SeriesRecord.ID?, opener: Source, stub: SeriesStub,
        resetting replaced: SeriesRecord.ID? = nil
    ) async {
        do {
            #if DEBUG
            try DemoMode.fault("details-load")
            if DemoMode.holds("details-load-offline") { throw NetworkError.offline }
            #endif

            let detail = try await opener.details(seriesSlug: stub.slug)
            let sourceSlug = opener.descriptor.slug
            let stubCover = stub.cover

            let ids = try await database.writer.write { db -> (SeriesRecord.ID, OriginRecord.ID) in
                guard
                    let sourceId =
                        try SourceRecord
                        .select(SourceRecord.Columns.id, as: SourceRecord.ID.self)
                        .filter(SourceRecord.Columns.slug == sourceSlug)
                        .fetchOne(db)
                else { throw RecordError.missingIdentifier }

                let known =
                    try OriginRecord
                    .filter(OriginRecord.Columns.sourceId == sourceId)
                    .filter([detail.slug, stub.slug].contains(OriginRecord.Columns.slug))
                    .fetchOne(db)

                if let known, let originId = known.id {
                    return (known.seriesId, originId)
                }

                let written = try Self.write(
                    detail,
                    sourceId: sourceId,
                    matching: stubCover,
                    into: existing,
                    in: db
                )
                if let replaced {
                    try SeriesEventRecord.record(.reset, for: written.0, related: replaced, in: db)
                }
                return written
            }

            observe(ids.0)
            assets.enqueue(series: ids.0)

            if existing != nil {
                let origin = Refresh.Origin(
                    id: ids.1.rawValue,
                    slug: stub.slug,
                    sourceSlug: sourceSlug,
                    name: opener.descriptor.name,
                    icon: opener.descriptor.icon
                )

                refresh.began(origin)
                let result = await refresher.chapters(
                    source: opener,
                    seriesSlug: stub.slug,
                    originId: ids.1
                )
                refresh.ended(origin, result)
            } else {
                _ = await refresher.chapters(source: opener, seriesSlug: stub.slug, originId: ids.1)
            }
        } catch {
            AppLog.shared.log("series load failed - \(error)", category: .details)
            failure = Failure(error, fallback: "Couldn't Load Series")
        }
    }

    func resetSeries() async {
        guard let id = seriesId else { return }
        guard let origin = sources.origins.first, let sourceSlug = origin.sourceSlug,
            let opener = registry.source(slug: sourceSlug)
        else {
            resetFailure = Failure(
                title: "Source Unavailable",
                message: "No installed source can open this series.",
                isRetryable: false
            )
            return
        }
        let stub = SeriesStub(slug: origin.slug, title: series.title, cover: series.cover)

        do {
            #if DEBUG
            try DemoMode.fault("details-reset")
            #endif

            try await database.writer.write { db in
                if try SeriesRecord.fetchOne(db, key: id.rawValue)?.inLibrary == true {
                    try SeriesEventRecord.record(.removed, for: id, in: db)
                }
                _ = try SeriesRecord.deleteOne(db, key: id.rawValue)
            }
        } catch {
            AppLog.shared.log("series reset failed - \(error)", category: .details)
            resetFailure = Failure(error, fallback: "Couldn't Reset Series")
            return
        }

        seriesId = nil
        held = nil
        await store(into: nil, opener: opener, stub: stub, resetting: id)
    }
}

extension DetailsComposer {
    nonisolated static func history(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws -> Stored.History {
        let panels = PanelBookmarkRecord.filter(PanelBookmarkRecord.Columns.seriesId == id.rawValue)
        let panelCount = try panels.fetchCount(db)
        let latest = try panels.order(PanelBookmarkRecord.Columns.createdDate.desc).fetchOne(db)

        let lineage = try SeriesEventRecord.lineage(of: id, in: db)
        let ids = lineage.map(\.rawValue)
        let marks = lineage.map { _ in "?" }.joined(separator: ", ")

        let (sessions, seconds) =
            try Row.fetchOne(
                db,
                sql: """
                    SELECT
                        COUNT(*) AS count,
                        IFNULL(SUM(
                            strftime('%s', \(ReadingSessionRecord.Columns.endedDate.name))
                            - strftime('%s', \(ReadingSessionRecord.Columns.startedDate.name))
                        ), 0) AS seconds
                    FROM \(ReadingSessionRecord.databaseTableName)
                    WHERE \(ReadingSessionRecord.Columns.seriesId.name) IN (\(marks))
                    """,
                arguments: StatementArguments(ids)
            ).map { ($0["count"] as Int? ?? 0, $0["seconds"] as Int? ?? 0) } ?? (0, 0)

        let completed = ReadingEventRecord.Kind.chapterCompleted.rawValue
        let firstEvent =
            try ReadingEventRecord
            .filter(ids.contains(ReadingEventRecord.Columns.seriesId))
            .filter(ReadingEventRecord.Columns.kind == completed)
            .order(ReadingEventRecord.Columns.occurredDate.asc)
            .fetchOne(db)

        let firstSession = try Date.fetchOne(
            db,
            sql: """
                SELECT MIN(\(ReadingSessionRecord.Columns.startedDate.name))
                FROM \(ReadingSessionRecord.databaseTableName)
                WHERE \(ReadingSessionRecord.Columns.seriesId.name) IN (\(marks))
                """,
            arguments: StatementArguments(ids)
        )

        let firstOpened = try Date.fetchOne(
            db,
            sql: """
                SELECT MIN(c.\(ChapterRecord.Columns.lastReadDate.name))
                FROM \(ChapterRecord.databaseTableName) c
                JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
                WHERE o.\(OriginRecord.Columns.seriesId.name) = ?
                """,
            arguments: [id]
        )

        let finished = try Date.fetchOne(
            db,
            sql: """
                SELECT MAX(first) FROM (
                    SELECT MIN(\(ReadingEventRecord.Columns.occurredDate.name)) AS first
                    FROM \(ReadingEventRecord.databaseTableName)
                    WHERE \(ReadingEventRecord.Columns.seriesId.name) IN (\(marks))
                      AND \(ReadingEventRecord.Columns.kind.name) = ?
                    GROUP BY \(ReadingEventRecord.Columns.chapterNumber.name)
                )
                """,
            arguments: StatementArguments(ids) + [completed]
        )

        let rereads =
            try Int.fetchOne(
                db,
                sql: """
                    SELECT COUNT(*) FROM (
                        SELECT \(ReadingEventRecord.Columns.chapterNumber.name)
                        FROM \(ReadingEventRecord.databaseTableName)
                        WHERE \(ReadingEventRecord.Columns.seriesId.name) IN (\(marks))
                          AND \(ReadingEventRecord.Columns.kind.name) = ?
                        GROUP BY \(ReadingEventRecord.Columns.chapterNumber.name)
                        HAVING COUNT(DISTINCT \(ReadingEventRecord.Columns.localDayKey.name)) > 1
                    )
                    """,
                arguments: StatementArguments(ids) + [completed]
            ) ?? 0

        return Stored.History(
            panels: panelCount,
            panelChapter: latest?.chapterNumber,
            sessions: sessions,
            seconds: seconds,
            firstRead: [firstSession, firstEvent?.occurredDate, firstOpened].compactMap { $0 }.min(),
            finished: finished,
            rereads: rereads
        )
    }

    nonisolated static func origins(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws -> [Stored.Origin] {
        let sql = """
            SELECT
                o.id AS id,
                o.\(OriginRecord.Columns.slug.name) AS slug,
                o.\(OriginRecord.Columns.url.name) AS url,
                o.\(OriginRecord.Columns.priority.name) AS priority,
                o.\(OriginRecord.Columns.chaptersFetchedDate.name) AS chaptersFetchedDate,
                md.\(MetadataRecord.Columns.fetchedDate.name) AS metadataFetchedDate,
                o.\(OriginRecord.Columns.fetchAttemptedDate.name) AS fetchAttemptedDate,
                o.\(OriginRecord.Columns.fetchError.name) AS fetchError,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug,
                src.\(SourceRecord.Columns.name.name) AS sourceName,
                src.\(SourceRecord.Columns.baseURL.name) AS sourceBaseURL,
                src.\(SourceRecord.Columns.referer.name) AS sourceReferer,
                src.\(SourceRecord.Columns.listURL.name) AS sourceListURL,
                (o.\(OriginRecord.Columns.sourceId.name) IS NULL) AS disconnected,
                COALESCE(src.\(SourceRecord.Columns.disabled.name), 0) AS disabled,
                COALESCE(src.\(SourceRecord.Columns.installed.name), 0) AS installed,
                (
                    SELECT COUNT(*)
                    FROM \(ChapterRecord.databaseTableName) c
                    WHERE c.\(ChapterRecord.Columns.originId.name) = o.id
                ) AS chapterCount
            FROM \(OriginRecord.databaseTableName) o
            JOIN \(SeriesRecord.databaseTableName) s ON s.id = o.\(OriginRecord.Columns.seriesId.name)
            LEFT JOIN \(SourceRecord.databaseTableName) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)
            LEFT JOIN \(MetadataRecord.databaseTableName) md ON md.\(MetadataRecord.Columns.originId.name) = o.id
            WHERE o.\(OriginRecord.Columns.seriesId.name) = ?
            ORDER BY
                (o.\(OriginRecord.Columns.sourceId.name) IS NULL OR COALESCE(src.\(SourceRecord.Columns.disabled.name), 0)) ASC,
                o.\(OriginRecord.Columns.priority.name) ASC,
                o.id ASC
            """

        return try Stored.Origin.fetchAll(db, sql: sql, arguments: [id])
    }

    nonisolated static func suppliers(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws -> [Stored.Supplier] {
        let sql = """
            SELECT
                md.id AS id,
                md.\(MetadataRecord.Columns.synopsis.name) AS synopsis,
                md.\(MetadataRecord.Columns.classification.name) AS classification,
                md.\(MetadataRecord.Columns.publication.name) AS publication,
                COALESCE(md.id = s.\(SeriesRecord.Columns.preferredSynopsisId.name), 0) AS isSynopsis,
                COALESCE(md.id = s.\(SeriesRecord.Columns.preferredClassificationId.name), 0) AS isClassification,
                COALESCE(md.id = s.\(SeriesRecord.Columns.preferredPublicationId.name), 0) AS isPublication,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug,
                src.\(SourceRecord.Columns.name.name) AS sourceName,
                st.\(SeriesTrackerRecord.Columns.tracker.name) AS tracker,
                (md.\(MetadataRecord.Columns.originId.name) IS NULL
                 AND md.\(MetadataRecord.Columns.trackerId.name) IS NULL) AS detached
            FROM \(MetadataRecord.databaseTableName) md
            JOIN \(SeriesRecord.databaseTableName) s ON s.id = md.\(MetadataRecord.Columns.seriesId.name)
            LEFT JOIN \(OriginRecord.databaseTableName) o ON o.id = md.\(MetadataRecord.Columns.originId.name)
            LEFT JOIN \(SourceRecord.databaseTableName) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)
            LEFT JOIN \(SeriesTrackerRecord.databaseTableName) st ON st.id = md.\(MetadataRecord.Columns.trackerId.name)
            WHERE md.\(MetadataRecord.Columns.seriesId.name) = ?
            ORDER BY
                (md.\(MetadataRecord.Columns.originId.name) IS NULL) ASC,
                o.\(OriginRecord.Columns.priority.name) ASC,
                md.id ASC
            """

        return try Stored.Supplier.fetchAll(db, sql: sql, arguments: [id])
    }

    nonisolated static func collections(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws -> [Stored.Collection] {
        let sql = """
            SELECT
                c.id AS id,
                c.\(CollectionRecord.Columns.name.name) AS name,
                (SELECT COUNT(*)
                   FROM \(SeriesCollectionRecord.databaseTableName) sc
                  WHERE sc.\(SeriesCollectionRecord.Columns.collectionId.name) = c.id) AS count,
                EXISTS(SELECT 1
                         FROM \(SeriesCollectionRecord.databaseTableName) sc
                        WHERE sc.\(SeriesCollectionRecord.Columns.collectionId.name) = c.id
                          AND sc.\(SeriesCollectionRecord.Columns.seriesId.name) = ?) AS contains
            FROM \(CollectionRecord.databaseTableName) c
            ORDER BY c."\(CollectionRecord.Columns.order.name)" ASC,
                     c.\(CollectionRecord.Columns.name.name) ASC
            """

        return try Stored.Collection.fetchAll(db, sql: sql, arguments: [id])
    }

    nonisolated static func titles(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws -> [Stored.Title] {
        let sql = """
            SELECT
                t.id AS id,
                t.\(TitleRecord.Columns.value.name) AS value,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug,
                src.\(SourceRecord.Columns.name.name) AS sourceName,
                st.\(SeriesTrackerRecord.Columns.tracker.name) AS tracker,
                COALESCE(t.id = s.\(SeriesRecord.Columns.preferredTitleId.name), 0) AS isPreferred
            FROM \(TitleRecord.databaseTableName) t
            JOIN \(SeriesRecord.databaseTableName) s ON s.id = t.\(TitleRecord.Columns.seriesId.name)
            LEFT JOIN \(MetadataRecord.databaseTableName) md ON md.id = t.\(TitleRecord.Columns.metadataId.name)
            LEFT JOIN \(OriginRecord.databaseTableName) o ON o.id = md.\(MetadataRecord.Columns.originId.name)
            LEFT JOIN \(SourceRecord.databaseTableName) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)
            LEFT JOIN \(SeriesTrackerRecord.databaseTableName) st ON st.id = md.\(MetadataRecord.Columns.trackerId.name)
            WHERE t.\(TitleRecord.Columns.seriesId.name) = ?
            ORDER BY t.\(TitleRecord.Columns.value.name) ASC, t.id ASC
            """

        return try Stored.Title.fetchAll(db, sql: sql, arguments: [id])
    }

    nonisolated static func covers(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws -> [Stored.Cover] {
        let sql = """
            SELECT
                c.id AS id,
                c.\(CoverRecord.Columns.url.name) AS url,
                c.\(CoverRecord.Columns.path.name) AS path,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug,
                src.\(SourceRecord.Columns.name.name) AS sourceName,
                st.\(SeriesTrackerRecord.Columns.tracker.name) AS tracker,
                COALESCE(c.id = s.\(SeriesRecord.Columns.preferredCoverId.name), 0) AS isPreferred
            FROM \(CoverRecord.databaseTableName) c
            JOIN \(SeriesRecord.databaseTableName) s ON s.id = c.\(CoverRecord.Columns.seriesId.name)
            LEFT JOIN \(MetadataRecord.databaseTableName) md ON md.id = c.\(CoverRecord.Columns.metadataId.name)
            LEFT JOIN \(OriginRecord.databaseTableName) o ON o.id = md.\(MetadataRecord.Columns.originId.name)
            LEFT JOIN \(SourceRecord.databaseTableName) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)
            LEFT JOIN \(SeriesTrackerRecord.databaseTableName) st ON st.id = md.\(MetadataRecord.Columns.trackerId.name)
            WHERE c.\(CoverRecord.Columns.seriesId.name) = ?
            ORDER BY c.id ASC
            """

        return try Stored.Cover.fetchAll(db, sql: sql, arguments: [id])
    }

    nonisolated static func write(
        _ detail: SeriesDetail,
        sourceId: SourceRecord.ID,
        matching stubCover: URL?,
        into existing: SeriesRecord.ID?,
        in db: Database
    ) throws -> (SeriesRecord.ID, OriginRecord.ID) {
        var series = SeriesRecord()
        let seriesId: SeriesRecord.ID

        if let existing {
            seriesId = existing
        } else {
            try series.insert(db)
            guard let inserted = series.id else { throw RecordError.missingIdentifier }
            seriesId = inserted
        }

        try SeriesLanguagePriorityRecord.seedDefaults(for: seriesId, in: db)

        let priority =
            try Int.fetchOne(
                db,
                sql: """
                    SELECT COALESCE(MAX(\(OriginRecord.Columns.priority.name)), -1) + 1
                    FROM \(OriginRecord.databaseTableName)
                    WHERE \(OriginRecord.Columns.seriesId.name) = ?
                    """,
                arguments: [seriesId]
            ) ?? 0

        var origin = OriginRecord(
            id: nil,
            seriesId: seriesId,
            sourceId: sourceId,
            slug: detail.slug,
            url: detail.url.absoluteString,
            priority: priority
        )
        try origin.insert(db)
        guard let originId = origin.id else { throw RecordError.missingIdentifier }

        let source = try SourceRecord.fetchOne(db, key: sourceId.rawValue)
        let supplier = MetadataRecord.supplier(
            source: source?.slug ?? "\(sourceId.rawValue)", origin: detail.slug)

        var metadata = try MetadataRecord.adopt(
            seriesId: seriesId, supplier: supplier, originId: originId, in: db)
        try metadata.updateChanges(db) {
            $0.synopsis = detail.synopsis
            $0.classification = detail.classification
            $0.publication = detail.publication
            $0.fetchedDate = .now
        }
        guard let metadataId = metadata.id else { throw RecordError.missingIdentifier }

        var preferredTitleId: TitleRecord.ID?
        for value in [detail.title] + detail.altTitles {
            let title = try TitleRecord.findOrCreate(
                TitleRecord(id: nil, seriesId: seriesId, metadataId: metadataId, value: value),
                in: db
            )
            if preferredTitleId == nil { preferredTitleId = title.id }
        }

        let pool = detail.covers + (stubCover.map { detail.covers.contains($0) ? [] : [$0] } ?? [])

        let primary = cover(among: detail.covers, matching: stubCover) ?? stubCover
        var preferredCoverId: CoverRecord.ID?
        for url in pool {
            let cover = try CoverRecord.findOrCreate(
                CoverRecord(
                    id: nil, seriesId: seriesId, metadataId: metadataId, url: url, path: nil),
                in: db
            )
            if url == primary { preferredCoverId = cover.id }
        }

        for name in detail.authors {
            try AuthorRecord.attach(name, to: seriesId, in: db)
        }

        for name in detail.tags {
            try TagRecord.attach(name, to: seriesId, in: db)
        }

        guard existing == nil else { return (seriesId, originId) }

        series.preferredTitleId = preferredTitleId
        series.preferredCoverId = preferredCoverId
        series.preferredSynopsisId = metadataId
        series.preferredClassificationId = metadataId
        series.preferredPublicationId = metadataId
        try series.update(db)

        return (seriesId, originId)
    }

    nonisolated static func cover(
        among covers: [URL],
        matching stub: URL?
    ) -> URL? {
        guard let stub else { return covers.first }
        if let exact = covers.first(where: { $0 == stub }) { return exact }

        let stem = stub.deletingPathExtension().lastPathComponent
        return covers.first { $0.deletingPathExtension().lastPathComponent == stem } ?? covers.first
    }

}
