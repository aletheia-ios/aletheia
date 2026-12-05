//
//  DetailsComposer+Identity.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/8/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

extension DetailsComposer {
    @MainActor
    @Observable
    final class Identity: DetailsApplying, DetailsWriting {
        private(set) var candidates: [Candidate] = []
        private(set) var matches: [Match] = []
        private(set) var isSearching = false
        private(set) var duplicates = 0

        private(set) var saving = false
        private(set) var failure: Failure?

        nonisolated static let limit = 10

        nonisolated static let pool = 40
        nonisolated static let titleSample = 12
        nonisolated static let ownSample = 6

        private let registry: Compositor.Registry
        private let assets: Compositor.Assets
        private let database: DatabaseClient

        init(registry: Compositor.Registry, assets: Compositor.Assets, database: DatabaseClient) {
            self.registry = registry
            self.assets = assets
            self.database = database
        }

        func apply(_ stored: Stored) {
            if duplicates != stored.duplicates { duplicates = stored.duplicates }
        }

        func clear() {
            failure = nil
        }

        var isAmbiguous: Bool { !candidates.isEmpty }

        func load(_ ids: [SeriesRecord.ID]) async -> Bool {
            do {
                let rows = try await database.reader.read { db in
                    try Self.candidates(for: ids, in: db)
                }

                candidates = rows.map(row(from:))
                return true
            } catch {
                AppLog.shared.log(
                    "candidates failed - \(error)", level: .error, category: .details)
                return false
            }
        }

        func dismiss() {
            candidates = []
        }

        func search(_ query: String, for id: SeriesRecord.ID) async {
            let text = query.trimmingCharacters(in: .whitespacesAndNewlines)

            isSearching = true
            defer { isSearching = false }

            do {
                #if DEBUG
                    try await DemoMode.park("details-merge")
                #endif

                let (definite, own, pools) = try await database.reader.read { db in
                    let definite = text.isEmpty ? try Self.definite(for: id, in: db) : []
                    let pool = text.isEmpty ? [] : try Self.ranked(for: id, matching: text, in: db)
                    return (
                        definite,
                        try Self.titles(for: [id], in: db)[id.rawValue] ?? [],
                        try Self.titles(for: pool, in: db)
                    )
                }

                guard !Task.isCancelled else { return }

                let ordered =
                    text.isEmpty
                    ? definite.map { (id: $0, score: 1.0) }
                    : Array(Self.rank(own: own, pools: pools).prefix(Self.limit))

                guard !Task.isCancelled else { return }
                guard !ordered.isEmpty else {
                    matches = []
                    return
                }

                let rows = try await database.reader.read { db in
                    try Self.candidates(for: ordered.map(\.id), in: db)
                }

                guard !Task.isCancelled else { return }

                let byId = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })

                matches = ordered.compactMap { entry in
                    guard let row = byId[entry.id.rawValue] else { return nil }
                    return self.match(from: row, score: entry.score, definite: text.isEmpty)
                }
            } catch {
                guard !Task.isCancelled else { return }

                AppLog.shared.log(
                    "merge candidates failed - \(error)", level: .error, category: .details)
                matches = []
            }
        }

        func reparent(_ held: SeriesRecord.ID, into target: SeriesRecord.ID) async -> Bool {
            saving = true
            defer { saving = false }

            do {
                try await database.writer.write { db in
                    try Self.reparent(from: held, into: target, in: db)
                    try Self.propagate(for: target, in: db)
                }
                return true
            } catch {
                AppLog.shared.log("series attachment failed - \(error)", category: .details)
                failure = Failure(error, fallback: "Couldn't Merge Series")
                return false
            }
        }

        func merge(_ series: SeriesRecord.ID, into target: SeriesRecord.ID) async -> Bool {
            saving = true
            defer { saving = false }

            do {
                try await database.writer.write { db in
                    try Self.merge(from: series, into: target, in: db)
                }
                matches = []
                AppLog.shared.log(
                    "merged series \(series.rawValue) into \(target.rawValue)",
                    category: .details
                )
                return true
            } catch {
                failure = Failure(error, fallback: "Couldn't Merge Series")
                AppLog.shared.log(
                    "merge into \(target.rawValue) failed - \(error)", level: .error,
                    category: .details)
                return false
            }
        }

        private func row(from row: Row) -> Candidate {
            Candidate(
                id: row.id,
                title: row.title,
                authors: row.authors,
                synopsis: row.synopsis,
                cover: artwork(row.cover, path: row.path),
                referer: referer(row.sourceSlug),
                sourceSlug: row.sourceSlug,
                read: row.read,
                total: row.total,
                lastReadDate: row.lastReadDate.known,
                addedDate: row.addedDate
            )
        }

        private func match(from row: Row, score: Double, definite: Bool) -> Match {
            Match(
                definite: definite,
                id: row.id,
                title: row.title,
                authors: row.authors,
                synopsis: row.synopsis,
                cover: artwork(row.cover, path: row.path),
                referer: referer(row.sourceSlug),
                sourceSlug: row.sourceSlug,
                status: row.status,
                publication: row.publication,
                origins: row.origins,
                read: row.read,
                total: row.total,
                score: score
            )
        }

        private func artwork(_ remote: URL?, path: String?) -> URL? {
            assets.local(for: path) ?? remote
        }

        private func referer(_ slug: String?) -> URL? {
            slug.flatMap { registry.source(slug: $0) }?.descriptor.referer
        }
    }
}

extension DetailsComposer {
    func attach(to target: Int64) async {
        let id = SeriesRecord.ID(rawValue: target)
        identity.dismiss()

        guard let held else {
            guard let opener, let stub else {
                failure = Failure(
                    title: "Source Unavailable",
                    message: "No installed source can open this series.",
                    isRetryable: false
                )
                return
            }
            await store(into: id, opener: opener, stub: stub)
            try? await database.writer.write { try Identity.propagate(for: id, in: $0) }
            return
        }

        guard await identity.reparent(held, into: id) else {
            failure = identity.failure
            identity.clear()
            return
        }

        self.held = nil
        observe(id)
    }

    func separate() async {
        identity.dismiss()
        await settle()
    }

    func merge(into target: Int64) async {
        guard let seriesId else { return }
        let id = SeriesRecord.ID(rawValue: target)
        guard id != seriesId else { return }

        guard await identity.merge(seriesId, into: id) else { return }

        observe(id)
    }
}

extension DetailsComposer.Identity {
    struct Candidate: Identifiable, Hashable {
        let id: Int64
        let title: String
        let authors: String?
        let synopsis: String?
        let cover: URL?
        let referer: URL?
        let sourceSlug: String?
        let read: Int
        let total: Int
        let lastReadDate: Date?
        let addedDate: Date

        var started: Bool { read > 0 }

        var meta: String {
            if let lastReadDate {
                return "Last read \(lastReadDate.formatted(.relative(presentation: .numeric)))"
            }
            return "Added \(addedDate.formatted(.dateTime.month(.abbreviated).year()))"
        }
    }

    struct Match: Identifiable, Hashable {
        let definite: Bool
        let id: Int64
        let title: String
        let authors: String?
        let synopsis: String?
        let cover: URL?
        let referer: URL?
        let sourceSlug: String?
        let status: Status
        let publication: Publication
        let origins: Int
        let read: Int
        let total: Int
        let score: Double

        var match: Int { Int((score * 100).rounded()) }
    }

    struct Row: Decodable, FetchableRecord, Sendable {
        let id: Int64
        let title: String
        let authors: String?
        let synopsis: String?
        let cover: URL?
        let path: String?
        let read: Int
        let total: Int
        let lastReadDate: Date
        let addedDate: Date
        let publication: Publication
        let status: Status
        let origins: Int
        let sourceSlug: String?
    }
}

extension DetailsComposer.Identity {
    nonisolated static func candidates(
        for ids: [SeriesRecord.ID],
        in db: Database
    ) throws -> [Row] {
        guard !ids.isEmpty else { return [] }

        let placeholders = ids.map { _ in "?" }.joined(separator: ", ")
        let sql = """
            SELECT
                v.\(RichfulEntryView.Columns.seriesId.name) AS id,
                v.\(RichfulEntryView.Columns.title.name) AS title,
                v.\(RichfulEntryView.Columns.authors.name) AS authors,
                v.\(RichfulEntryView.Columns.synopsis.name) AS synopsis,
                v.\(RichfulEntryView.Columns.cover.name) AS cover,
                v.\(RichfulEntryView.Columns.path.name) AS path,
                v.\(RichfulEntryView.Columns.readChapterCount.name) AS read,
                v.\(RichfulEntryView.Columns.totalChapterCount.name) AS total,
                v.\(RichfulEntryView.Columns.lastReadDate.name) AS lastReadDate,
                v.\(RichfulEntryView.Columns.addedDate.name) AS addedDate,
                v.\(RichfulEntryView.Columns.publication.name) AS publication,
                (SELECT sr.\(SeriesRecord.Columns.status.name)
                   FROM \(SeriesRecord.databaseTableName) sr
                  WHERE sr.id = v.\(RichfulEntryView.Columns.seriesId.name)) AS status,
                (SELECT COUNT(*)
                   FROM \(OriginRecord.databaseTableName) oc
                  WHERE oc.\(OriginRecord.Columns.seriesId.name) = v.\(RichfulEntryView.Columns.seriesId.name)) AS origins,
                (SELECT src.\(SourceRecord.Columns.slug.name)
                   FROM \(OriginRecord.databaseTableName) o
                   JOIN \(SourceRecord.databaseTableName) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)
                  WHERE o.\(OriginRecord.Columns.seriesId.name) = v.\(RichfulEntryView.Columns.seriesId.name)
                  ORDER BY o.\(OriginRecord.Columns.priority.name) ASC LIMIT 1) AS sourceSlug
            FROM \(RichfulEntryView.databaseTableName) v
            WHERE v.\(RichfulEntryView.Columns.seriesId.name) IN (\(placeholders))
            """

        return try Row.fetchAll(db, sql: sql, arguments: StatementArguments(ids.map(\.rawValue)))
    }

    nonisolated static func definite(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws -> [SeriesRecord.ID] {
        let sql = """
            SELECT DISTINCT t.\(TitleRecord.Columns.seriesId.name) AS id
            FROM \(TitleRecord.databaseTableName) t
            JOIN \(SeriesRecord.databaseTableName) s ON s.id = t.\(TitleRecord.Columns.seriesId.name)
            WHERE s.\(SeriesRecord.Columns.inLibrary.name) = 1
              AND t.\(TitleRecord.Columns.seriesId.name) != ?
              AND t.\(TitleRecord.Columns.value.name) IN (
                  SELECT \(TitleRecord.Columns.value.name)
                  FROM \(TitleRecord.databaseTableName)
                  WHERE \(TitleRecord.Columns.seriesId.name) = ?
              )

            UNION

            SELECT DISTINCT k.\(SeriesTrackerRecord.Columns.seriesId.name) AS id
            FROM \(SeriesTrackerRecord.databaseTableName) k
            JOIN \(SeriesRecord.databaseTableName) s2
              ON s2.id = k.\(SeriesTrackerRecord.Columns.seriesId.name)
            WHERE s2.\(SeriesRecord.Columns.inLibrary.name) = 1
              AND k.\(SeriesTrackerRecord.Columns.seriesId.name) != ?
              AND (k.\(SeriesTrackerRecord.Columns.tracker.name),
                   k.\(SeriesTrackerRecord.Columns.remoteId.name)) IN (
                  SELECT \(SeriesTrackerRecord.Columns.tracker.name),
                         \(SeriesTrackerRecord.Columns.remoteId.name)
                  FROM \(SeriesTrackerRecord.databaseTableName)
                  WHERE \(SeriesTrackerRecord.Columns.seriesId.name) = ?
              )
            """

        return try Int64.fetchAll(db, sql: sql, arguments: [id, id, id, id])
            .map(SeriesRecord.ID.init(rawValue:))
    }

    nonisolated static func ranked(
        for id: SeriesRecord.ID,
        matching query: String,
        in db: Database
    ) throws -> [SeriesRecord.ID] {
        guard let pattern = FTS5Pattern(matchingAllPrefixesIn: query) else { return [] }

        let table = SeriesFTS5View.databaseTableName
        let sql = """
            SELECT f.rowid AS id
            FROM \(table) f
            JOIN \(SeriesRecord.databaseTableName) s ON s.id = f.rowid
            WHERE \(table) MATCH ?
              AND s.\(SeriesRecord.Columns.inLibrary.name) = 1
              AND s.id != ?
            ORDER BY bm25(\(table))
            LIMIT ?
            """

        return try Int64.fetchAll(db, sql: sql, arguments: [pattern, id, pool])
            .map(SeriesRecord.ID.init(rawValue:))
    }

    nonisolated static func titles(
        for ids: [SeriesRecord.ID],
        in db: Database
    ) throws -> [Int64: [String]] {
        guard !ids.isEmpty else { return [:] }

        let rows =
            try GRDB.Row.fetchAll(
                db,
                sql: """
                    SELECT \(TitleRecord.Columns.seriesId.name) AS seriesId,
                           \(TitleRecord.Columns.value.name) AS value
                    FROM \(TitleRecord.databaseTableName)
                    WHERE \(TitleRecord.Columns.seriesId.name) IN (\(ids.map { _ in "?" }.joined(separator: ", ")))
                    ORDER BY \(TitleRecord.Columns.seriesId.name), \(TitleRecord.Columns.id.name)
                    """,
                arguments: StatementArguments(ids.map(\.rawValue))
            )

        var pools: [Int64: [String]] = [:]
        for row in rows {
            pools[row["seriesId"], default: []].append(row["value"])
        }
        return pools
    }

    nonisolated static func rank(
        own: [String],
        pools: [Int64: [String]]
    ) -> [(id: SeriesRecord.ID, score: Double)] {
        let sources = own.prefix(ownSample).map(Similarity.normalized)
        guard !sources.isEmpty else { return [] }

        var scored: [(id: SeriesRecord.ID, score: Double)] = []
        scored.reserveCapacity(pools.count)

        for (id, titles) in pools {
            if Task.isCancelled { return [] }

            var best = 0.0
            for title in titles.prefix(titleSample) {
                let candidate = Similarity.normalized(title)
                for source in sources {
                    best = max(best, Similarity.score(normalized: source, normalized: candidate))
                    if best == 1 { break }
                }
                if best == 1 { break }
            }
            scored.append((id: SeriesRecord.ID(rawValue: id), score: best))
        }

        return scored.sorted { $0.score > $1.score }
    }

    nonisolated static func merge(
        from series: SeriesRecord.ID,
        into target: SeriesRecord.ID,
        in db: Database
    ) throws {
        try DetailsComposer.Library.adopt(from: series, into: target, in: db)
        try reparent(from: series, into: target, in: db)
        try propagate(for: target, in: db)
    }

    nonisolated static func reparent(
        from series: SeriesRecord.ID,
        into target: SeriesRecord.ID,
        in db: Database
    ) throws {
        var next =
            try Int.fetchOne(
                db,
                sql: """
                    SELECT COALESCE(MAX(\(OriginRecord.Columns.priority.name)), -1) + 1
                    FROM \(OriginRecord.databaseTableName)
                    WHERE \(OriginRecord.Columns.seriesId.name) = ?
                    """,
                arguments: [target]
            ) ?? 0

        let origins =
            try OriginRecord
            .filter(OriginRecord.Columns.seriesId == series)
            .order(OriginRecord.Columns.priority.asc, OriginRecord.Columns.id.asc)
            .fetchAll(db)

        for origin in origins {
            guard let originId = origin.id else { continue }

            try db.execute(
                sql: """
                    UPDATE \(OriginRecord.databaseTableName)
                    SET \(OriginRecord.Columns.seriesId.name) = ?, \(OriginRecord.Columns.priority.name) = ?
                    WHERE id = ?
                    """,
                arguments: [target, next, originId]
            )
            next += 1
        }

        for table in [
            MetadataRecord.databaseTableName,
            TitleRecord.databaseTableName,
            CoverRecord.databaseTableName,
        ] {
            try db.execute(
                sql: "UPDATE OR IGNORE \(table) SET seriesId = ? WHERE seriesId = ?",
                arguments: [target, series]
            )
        }

        _ =
            try PanelBookmarkRecord
            .filter(PanelBookmarkRecord.Columns.seriesId == series)
            .updateAll(db, PanelBookmarkRecord.Columns.seriesId.set(to: target))

        try db.execute(
            sql: "DELETE FROM \(SeriesRecord.databaseTableName) WHERE id = ?",
            arguments: [series]
        )

        try SeriesEventRecord.record(.merged, for: target, related: series, in: db)

        try SeriesFTS5View.reindex([target], in: db)
    }

    nonisolated static func propagate(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws {
        let sql = """
            SELECT DISTINCT c.\(ChapterRecord.Columns.number.name)
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
            WHERE o.\(OriginRecord.Columns.seriesId.name) = ?
              AND c.\(ChapterRecord.Columns.number.name) <= (
                SELECT MAX(r.\(ChapterRecord.Columns.number.name))
                FROM \(ChapterRecord.databaseTableName) r
                JOIN \(OriginRecord.databaseTableName) ro ON ro.id = r.\(ChapterRecord.Columns.originId.name)
                WHERE ro.\(OriginRecord.Columns.seriesId.name) = ?
                  AND r.\(ChapterRecord.Columns.progress.name) >= 1
              )
            """
        let numbers = try Double.fetchAll(db, sql: sql, arguments: [id, id])
        try ChapterRecord.apply(progress: 1.0, toNumbers: numbers, in: id, monotonic: true, db: db)

        try SeriesTrackerRecord.enqueue(for: id, in: db)
    }
}
