//
//  HomeViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

@MainActor
@Observable
final class HomeViewModel {
    private let database: DatabaseClient
    private let assets: Compositor.Assets
    private let registry: Compositor.Registry

    private(set) var snapshot: Snapshot?
    private(set) var failure: Failure?
    private(set) var sourceUpdates = 0

    @ObservationIgnored private var stream: Task<Void, Never>?

    private var dismissed: [SeriesRecord.ID: Date]

    private enum Rule {
        static let window: TimeInterval = 30 * 24 * 60 * 60
        static let continueLimit = 10
        static let continueBatch = 20
        static let addedLimit = 12
        static let updateLimit = 5
    }

    init(database: DatabaseClient, assets: Compositor.Assets, registry: Compositor.Registry) {
        self.database = database
        self.assets = assets
        self.registry = registry

        if let data = UserDefaults.standard.data(forKey: Preferences.Key.homeDismissed),
            let stored = try? JSONDecoder().decode([Int64: Date].self, from: data)
        {
            dismissed = Dictionary(
                uniqueKeysWithValues: stored.map { (SeriesRecord.ID(rawValue: $0.key), $0.value) })
        } else {
            dismissed = [:]
        }
    }

    var continueReading: [ContinueEntry] { snapshot?.continueReading ?? [] }

    var recentlyAdded: [AddedEntry] { snapshot?.recentlyAdded ?? [] }

    var updates: [UpdateEntry] { snapshot?.updates ?? [] }

    var failingSources: Int { snapshot?.failingSources ?? 0 }
    var failingTrackers: Int { snapshot?.failingTrackers ?? 0 }

    var isEmpty: Bool {
        snapshot != nil && continueReading.isEmpty && updates.isEmpty && recentlyAdded.isEmpty
    }

    func dismiss(_ id: SeriesRecord.ID) {
        dismissed[id] = .now
        let raw = Dictionary(uniqueKeysWithValues: dismissed.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(raw) {
            UserDefaults.standard.set(data, forKey: Preferences.Key.homeDismissed)
        }
        stream?.cancel()
        stream = nil
        observe()
    }

    // MARK: Observation

    func observe() {
        guard stream == nil else { return }
        #if DEBUG
            if DemoMode.holds("home") { return }
        #endif
        let asOf = Date.now
        let cutoff = asOf.addingTimeInterval(-Rule.window)

        let hidden = Dictionary(uniqueKeysWithValues: dismissed.map { ($0.key.rawValue, $0.value) })

        stream = Task { [weak self, database, registry] in
            let observation =
                ValueObservation
                .tracking { db in
                    #if DEBUG
                        try DemoMode.fault("home")
                    #endif

                    return try Self.stored(
                        cutoff: cutoff,
                        hidden: hidden,
                        canRead: { $0.flatMap(registry.source(slug:)) != nil },
                        in: db
                    )
                }
                .removeDuplicates()

            do {
                for try await stored in observation.values(in: database.reader) {
                    guard let self, !Task.isCancelled else { break }
                    let next = Snapshot(stored, assets: self.assets)
                    if next != self.snapshot { self.snapshot = next }
                    if self.failure != nil { self.failure = nil }
                }
            } catch {
                guard let self else { return }
                self.failure = Failure(error, fallback: "Couldn't Load Home")
                AppLog.shared.log(
                    "home observation failed - \(error)", level: .error, category: .app)
            }
        }
    }

    func pause() {
        stream?.cancel()
        stream = nil
    }

    func checkSourceUpdates(lists: SourceLists) async {
        await lists.refreshAll()
        let found = (try? await lists.updates().filter { $0.blocked == nil }.count) ?? 0
        sourceUpdates = found
    }

    func retry() {
        stream?.cancel()
        stream = nil
        failure = nil
        observe()
    }

    func markNewRead(_ seriesIds: [SeriesRecord.ID]) async {
        await Self.markNewRead(seriesIds, database: database)
    }

    nonisolated static func markNewRead(_ seriesIds: [SeriesRecord.ID], database: DatabaseClient)
        async
    {
        do {
            try await database.writer.write { db in try markNewRead(seriesIds, in: db) }
        } catch {
            AppLog.shared.log(
                "marking \(seriesIds.count) series' new chapters read failed - \(error)",
                level: .error, category: .app)
        }
    }

    // MARK: Query

    fileprivate struct Stored: Equatable, Sendable {
        var continueRows: [ContinueRow]
        var updateRows: [UpdateRow]
        var addedRows: [EntryRow]
        var failingSources: Int
        var failingTrackers: Int
    }

    struct UpdateRow: Equatable, Sendable {
        let entry: EntryRow
        let count: Int
        let latest: Date
        let target: ContinueTarget
        var authors: String? = nil
        var totalChapters: Int = 0
        var readChapters: Int = 0
        var sources: [String] = []
    }

    struct EntryRow: Equatable, Sendable {
        let seriesId: Int64
        let title: String
        let cover: URL?
        let path: String?
        let unreadCount: Int
        let lastReadDate: Date
        let addedDate: Date
        let adult: Bool
        let publication: Publication?
        let sourceId: Int64?

        init(_ entry: EntryView) {
            sourceId = entry.sourceId
            seriesId = entry.seriesId
            title = entry.title
            cover = entry.cover
            path = entry.path
            unreadCount = entry.unreadCount
            lastReadDate = entry.lastReadDate
            addedDate = entry.addedDate
            adult = entry.classification == .Explicit
            publication = entry.publication
        }
    }

    fileprivate struct ContinueRow: Equatable, Sendable {
        let entry: EntryRow
        let target: ContinueTarget
        let totalChapters: Int
        var rich: RichDetail?
        var trackers: Set<Tracker> = []
    }

    fileprivate struct RichDetail: Equatable, Sendable, Decodable, FetchableRecord {
        let seriesId: Int64
        let authorList: String?
        let lastReadNumber: Double?

        var authors: String? { authorList?.isEmpty == true ? nil : authorList }
    }

    nonisolated private static func authors(of ids: [Int64], in db: Database) throws
        -> [Int64: String]
    {
        try RichfulEntryView
            .select(RichfulEntryView.Columns.seriesId, RichfulEntryView.Columns.authors)
            .filter(ids.contains(RichfulEntryView.Columns.seriesId))
            .asRequest(of: Row.self)
            .fetchAll(db)
            .reduce(into: [Int64: String]()) { out, row in
                guard let list: String = row[RichfulEntryView.Columns.authors], !list.isEmpty
                else { return }
                out[row[RichfulEntryView.Columns.seriesId]] = list
            }
    }

    nonisolated private static func stored(
        cutoff: Date,
        hidden: [Int64: Date],
        canRead: (String?) -> Bool,
        in db: Database
    ) throws -> Stored {
        let excluded = try CollectionGate.hiddenFromHome(in: db)

        let library =
            EntryView
            .filter(EntryView.Columns.inLibrary == true)
            .filter(!excluded.contains(EntryView.Columns.seriesId))

        let added = try recentlyAdded(excluding: excluded, limit: Rule.addedLimit).fetchAll(db)

        let continueRows = try continuing(
            from: library, cutoff: cutoff, hidden: hidden, canRead: canRead, in: db)

        return Stored(
            continueRows: continueRows,
            updateRows: try updating(
                excluded: excluded, limit: Rule.updateLimit, canRead: canRead, in: db),
            addedRows: added.map { EntryRow($0) },
            failingSources: try failing(in: db),
            failingTrackers: try failingLinks(in: db)
        )
    }

    nonisolated static func recentlyAdded(excluding excluded: Set<Int64>, limit: Int)
        -> QueryInterfaceRequest<EntryView>
    {
        let newest =
            SeriesRecord
            .select(SeriesRecord.Columns.id)
            .filter(SeriesRecord.Columns.inLibrary == true)
            .filter(!excluded.contains(SeriesRecord.Columns.id))
            .order(SeriesRecord.Columns.addedDate.desc)
            .limit(limit)

        return
            EntryView
            .filter(newest.contains(EntryView.Columns.seriesId))
            .order(EntryView.Columns.addedDate.desc)
    }

    nonisolated static func markNewRead(_ seriesIds: [SeriesRecord.ID], in db: Database) throws {
        guard !seriesIds.isEmpty else { return }
        let marks = seriesIds.map { _ in "?" }.joined(separator: ", ")
        let sql = """
            SELECT bc.seriesId AS seriesId, c.\(ChapterRecord.Columns.number.name) AS number
            FROM \(BestChapterView.databaseTableName) bc
            JOIN \(ChapterRecord.databaseTableName) c ON c.id = bc.chapterId
            JOIN \(SeriesRecord.databaseTableName) s ON s.id = bc.seriesId
            WHERE bc.seriesId IN (\(marks))
              AND bc.rank = 1
              AND bc.isVisible = 1
              AND c.\(ChapterRecord.Columns.publishedDate.name) > s.\(SeriesRecord.Columns.addedDate.name)
              AND c.\(ChapterRecord.Columns.progress.name) < 1.0
            """
        let rows = try Row.fetchAll(
            db, sql: sql, arguments: StatementArguments(seriesIds.map(\.rawValue)))
        let numbers = Dictionary(grouping: rows) { $0["seriesId"] as Int64 }

        for (id, rows) in numbers {
            let seriesId = SeriesRecord.ID(rawValue: id)
            try ChapterRecord.apply(
                progress: 1.0, toNumbers: rows.map { $0["number"] }, in: seriesId, db: db)
            try SeriesTrackerRecord.enqueue(for: seriesId, in: db)
        }
    }

    nonisolated static func updating(
        excluded: Set<Int64>,
        limit: Int,
        canRead: (String?) -> Bool,
        in db: Database
    ) throws -> [UpdateRow] {
        let sql = """
            SELECT
                bc.seriesId AS seriesId,
                COUNT(*) AS count,
                MAX(c.\(ChapterRecord.Columns.publishedDate.name)) AS latest
            FROM \(BestChapterView.databaseTableName) bc
            JOIN \(ChapterRecord.databaseTableName) c ON c.id = bc.chapterId
            JOIN \(SeriesRecord.databaseTableName) s ON s.id = bc.seriesId
            WHERE bc.rank = 1
              AND bc.isVisible = 1
              AND s.\(SeriesRecord.Columns.inLibrary.name) = 1
              AND c.\(ChapterRecord.Columns.publishedDate.name) > s.\(SeriesRecord.Columns.addedDate.name)
              AND c.\(ChapterRecord.Columns.progress.name) < 1.0
            GROUP BY bc.seriesId
            ORDER BY latest DESC
            LIMIT \(limit + excluded.count)
            """

        let grouped = try Row.fetchAll(db, sql: sql).compactMap { row -> (Int64, Int, Date)? in
            let id: Int64 = row["seriesId"]
            guard !excluded.contains(id) else { return nil }
            return (id, row["count"], row["latest"])
        }
        guard !grouped.isEmpty else { return [] }

        let ids = grouped.map { $0.0 }
        let entries =
            try EntryView
            .filter(ids.contains(EntryView.Columns.seriesId))
            .fetchAll(db)
            .reduce(into: [Int64: EntryView]()) { $0[$1.seriesId] = $1 }

        let (targets, tallies) = try ContinueTarget.tallied(for: ids, canRead: canRead, in: db)
        let authors = try Self.authors(of: ids, in: db)
        let sources = try reporting(ids, in: db)

        return grouped.prefix(limit).compactMap { id, count, latest in
            guard let entry = entries[id], let target = targets[id] else { return nil }
            return UpdateRow(
                entry: EntryRow(entry), count: count, latest: latest, target: target,
                authors: authors[id], totalChapters: tallies[id]?.total ?? 0,
                readChapters: tallies[id]?.read ?? 0, sources: sources[id] ?? [])
        }
    }

    nonisolated private static func reporting(_ ids: [Int64], in db: Database) throws
        -> [Int64: [String]]
    {
        let marks = ids.map { _ in "?" }.joined(separator: ", ")
        let sql = """
            SELECT
                bc.seriesId AS seriesId,
                src.\(SourceRecord.Columns.slug.name) AS slug,
                COUNT(*) AS count
            FROM \(BestChapterView.databaseTableName) bc
            JOIN \(ChapterRecord.databaseTableName) c ON c.id = bc.chapterId
            JOIN \(SeriesRecord.databaseTableName) s ON s.id = bc.seriesId
            JOIN \(OriginRecord.databaseTableName) o ON o.id = bc.originId
            JOIN \(SourceRecord.databaseTableName) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)
            WHERE bc.seriesId IN (\(marks))
              AND bc.isVisible = 1
              AND c.\(ChapterRecord.Columns.publishedDate.name) > s.\(SeriesRecord.Columns.addedDate.name)
              AND c.\(ChapterRecord.Columns.progress.name) < 1.0
            GROUP BY bc.seriesId, src.\(SourceRecord.Columns.slug.name)
            ORDER BY count DESC, slug
            """

        return try Row.fetchAll(db, sql: sql, arguments: StatementArguments(ids))
            .reduce(into: [Int64: [String]]()) { out, row in
                let seriesId: Int64 = row["seriesId"]
                out[seriesId, default: []].append(row["slug"])
            }
    }

    nonisolated static func activity(
        excluded: Set<Int64>,
        since: Date,
        in db: Database
    ) throws -> [Date] {
        let exclusion =
            excluded.isEmpty
            ? "" : "AND bc.seriesId NOT IN (\(excluded.map(String.init).joined(separator: ",")))"

        let sql = """
            SELECT c.\(ChapterRecord.Columns.publishedDate.name) AS publishedDate
            FROM \(BestChapterView.databaseTableName) bc
            JOIN \(ChapterRecord.databaseTableName) c ON c.id = bc.chapterId
            JOIN \(SeriesRecord.databaseTableName) s ON s.id = bc.seriesId
            WHERE bc.rank = 1
              AND bc.isVisible = 1
              AND s.\(SeriesRecord.Columns.inLibrary.name) = 1
              AND c.\(ChapterRecord.Columns.publishedDate.name) > s.\(SeriesRecord.Columns.addedDate.name)
              AND c.\(ChapterRecord.Columns.publishedDate.name) >= ?
              \(exclusion)
            """

        return try Date.fetchAll(db, sql: sql, arguments: [since])
    }

    nonisolated private static func continuing(
        from library: QueryInterfaceRequest<EntryView>,
        cutoff: Date,
        hidden: [Int64: Date],
        canRead: (String?) -> Bool,
        in db: Database
    ) throws -> [ContinueRow] {
        var rows: [ContinueRow] = []
        var offset = 0

        while rows.count < Rule.continueLimit {
            let page =
                try library
                .filter(EntryView.Columns.lastReadDate >= cutoff)
                .filter(
                    sql: """
                        EXISTS (
                            SELECT 1 FROM \(ChapterRecord.databaseTableName) c
                            JOIN \(OriginRecord.databaseTableName) o
                                ON o.\(OriginRecord.Columns.id.name) = c.\(ChapterRecord.Columns.originId.name)
                            WHERE o.\(OriginRecord.Columns.seriesId.name) = \(EntryView.databaseTableName).\(EntryView.Columns.seriesId.name)
                              AND c.\(ChapterRecord.Columns.progress.name) > 0
                        )
                        """
                )
                .order(EntryView.Columns.lastReadDate.desc)
                .limit(Rule.continueBatch, offset: offset)
                .fetchAll(db)

            guard !page.isEmpty else { break }
            offset += page.count

            let visible = page.filter { entry in
                guard let since = hidden[entry.seriesId] else { return true }
                return entry.lastReadDate > since
            }
            let (targets, tallies) = try ContinueTarget.tallied(
                for: visible.map(\.seriesId), canRead: canRead, in: db)

            rows += visible.compactMap { entry in
                targets[entry.seriesId].map {
                    ContinueRow(
                        entry: EntryRow(entry), target: $0,
                        totalChapters: tallies[entry.seriesId]?.total ?? 0)
                }
            }

            guard page.count == Rule.continueBatch else { break }
        }

        let rail = Array(rows.prefix(Rule.continueLimit))
        guard !rail.isEmpty else { return [] }

        let ids = rail.map(\.entry.seriesId)
        let rich =
            try RichfulEntryView
            .select(
                RichfulEntryView.Columns.seriesId,
                RichfulEntryView.Columns.authors.forKey("authorList"),
                RichfulEntryView.Columns.lastReadChapterNumber.forKey("lastReadNumber")
            )
            .filter(ids.contains(RichfulEntryView.Columns.seriesId))
            .asRequest(of: RichDetail.self)
            .fetchAll(db)
            .reduce(into: [Int64: RichDetail]()) { $0[$1.seriesId] = $1 }

        let linked =
            try SeriesTrackerRecord
            .select(SeriesTrackerRecord.Columns.seriesId, SeriesTrackerRecord.Columns.tracker)
            .filter(ids.contains(SeriesTrackerRecord.Columns.seriesId))
            .asRequest(of: Row.self)
            .fetchAll(db)
            .reduce(into: [Int64: Set<Tracker>]()) { out, row in
                let raw: String = row[SeriesTrackerRecord.Columns.tracker]
                guard let tracker = Tracker(rawValue: raw) else { return }
                let seriesId: Int64 = row[SeriesTrackerRecord.Columns.seriesId]
                out[seriesId, default: []].insert(tracker)
            }

        return rail.map { row in
            var row = row
            row.rich = rich[row.entry.seriesId]
            row.trackers = linked[row.entry.seriesId] ?? []
            return row
        }
    }

    nonisolated private static func failing(in db: Database) throws -> Int {
        try Int.fetchOne(
            db,
            sql: """
                SELECT COUNT(DISTINCT o.\(OriginRecord.Columns.sourceId.name))
                FROM \(OriginRecord.databaseTableName) o
                JOIN \(EntryView.databaseTableName) e
                  ON e.\(EntryView.Columns.seriesId.name) = o.\(OriginRecord.Columns.seriesId.name)
                WHERE o.\(OriginRecord.Columns.fetchError.name) IS NOT NULL
                  AND e.\(EntryView.Columns.inLibrary.name) = 1
                """
        ) ?? 0
    }

    nonisolated private static func failingLinks(in db: Database) throws -> Int {
        try Int.fetchOne(
            db,
            sql: """
                SELECT COUNT(DISTINCT t.\(SeriesTrackerRecord.Columns.seriesId.name))
                FROM \(SeriesTrackerRecord.databaseTableName) t
                JOIN \(EntryView.databaseTableName) e
                  ON e.\(EntryView.Columns.seriesId.name) = t.\(SeriesTrackerRecord.Columns.seriesId.name)
                WHERE t.\(SeriesTrackerRecord.Columns.syncError.name) IS NOT NULL
                  AND e.\(EntryView.Columns.inLibrary.name) = 1
                """
        ) ?? 0
    }

}

// MARK: - Snapshot

extension HomeViewModel {
    struct Snapshot: Equatable {
        let continueReading: [ContinueEntry]
        let updates: [UpdateEntry]
        let recentlyAdded: [AddedEntry]
        let failingSources: Int
        let failingTrackers: Int
        fileprivate init(_ stored: Stored, assets: Compositor.Assets) {
            failingSources = stored.failingSources
            failingTrackers = stored.failingTrackers
            updates = stored.updateRows.map { UpdateEntry($0, assets: assets) }
            continueReading = stored.continueRows.map {
                ContinueEntry(
                    id: SeriesRecord.ID(rawValue: $0.entry.seriesId),
                    title: $0.entry.title,
                    cover: assets.local(for: $0.entry.path) ?? $0.entry.cover,
                    unreadCount: $0.entry.unreadCount,
                    lastReadDate: $0.entry.lastReadDate,
                    target: $0.target,
                    adult: $0.entry.adult,
                    authors: $0.rich?.authors,
                    publication: $0.entry.publication,
                    totalChapters: $0.totalChapters,
                    lastReadNumber: $0.rich?.lastReadNumber,
                    trackers: $0.trackers,
                    sourceId: $0.entry.sourceId
                )
            }
            recentlyAdded = stored.addedRows.map {
                AddedEntry(
                    id: SeriesRecord.ID(rawValue: $0.seriesId),
                    title: $0.title,
                    cover: assets.local(for: $0.path) ?? $0.cover,
                    unreadCount: $0.unreadCount,
                    addedDate: $0.addedDate,
                    adult: $0.adult,
                    sourceId: $0.sourceId
                )
            }
        }
    }

    struct ContinueEntry: Identifiable, Hashable {
        let id: SeriesRecord.ID
        let title: String
        let cover: URL?
        let unreadCount: Int
        let lastReadDate: Date
        let target: ContinueTarget
        let adult: Bool
        var authors: String?
        var publication: Publication?
        var totalChapters: Int = 0
        var lastReadNumber: Double?
        var trackers: Set<Tracker> = []
        var sourceId: Int64? = nil
    }

    struct UpdateEntry: Identifiable, Hashable {
        let id: SeriesRecord.ID
        let title: String
        let cover: URL?
        let count: Int
        let latest: Date
        let target: ContinueTarget
        let adult: Bool
        var authors: String? = nil
        var totalChapters: Int = 0
        var readChapters: Int = 0
        var sources: [String] = []
        let sourceId: Int64?

        init(_ row: UpdateRow, assets: Compositor.Assets) {
            sourceId = row.entry.sourceId
            id = SeriesRecord.ID(rawValue: row.entry.seriesId)
            title = row.entry.title
            cover = assets.local(for: row.entry.path) ?? row.entry.cover
            count = row.count
            latest = row.latest
            target = row.target
            adult = row.entry.adult
            authors = row.authors
            totalChapters = row.totalChapters
            readChapters = row.readChapters
            sources = row.sources
        }
    }

    struct AddedEntry: Identifiable, Hashable {
        let id: SeriesRecord.ID
        let title: String
        let cover: URL?
        let unreadCount: Int
        let addedDate: Date
        let adult: Bool
        var sourceId: Int64? = nil
    }
}
