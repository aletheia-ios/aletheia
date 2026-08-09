//
//  Compositor+LibraryRefresh.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import GRDB
import Tagged
import Observation

extension Compositor {
    @MainActor
    @Observable
    final class LibraryRefresh {
        private let database: DatabaseClient
        private let registry: Registry
        private let refresher: Refresh
        private let log: AppLog

        private(set) var scope: String?
        private(set) var current: String?
        private(set) var completed = 0
        private(set) var total = 0
        private(set) var failures = 0

        private(set) var active: Set<Int64> = []

        @ObservationIgnored private var run: Task<Void, Never>?

        var isRunning: Bool { run != nil }

        private enum Limits {
            static let width = 6
        }

        nonisolated init(
            database: DatabaseClient,
            registry: Registry,
            refresher: Refresh,
            log: AppLog = .shared
        ) {
            self.database = database
            self.registry = registry
            self.refresher = refresher
            self.log = log
        }

        func start(collection: CollectionRecord.ID? = nil, named name: String? = nil) {
            guard run == nil else { return }

            let sort = LibrarySort(
                rawValue: UserDefaults.standard.string(forKey: Preferences.Key.librarySort) ?? ""
            ) ?? Preferences.Default.librarySort
            let ascending = UserDefaults.standard.object(forKey: Preferences.Key.librarySortAscending) as? Bool
                ?? Preferences.Default.librarySortAscending

            scope = name
            current = nil
            completed = 0
            total = 0
            failures = 0

            run = Task { [weak self] in
                await self?.walk(collection: collection, sort: sort, ascending: ascending)
                self?.finish()
            }
        }

        func cancel() {
            run?.cancel()
            Task { [refresher] in await refresher.cancelAll() }
        }

        private func finish() {
            run = nil
            active = []
            current = nil
            scope = nil
            total = 0
        }

        private func walk(collection: CollectionRecord.ID?, sort: LibrarySort, ascending: Bool) async {
            let work: [Series]
            do {
                work = try await database.reader.read { [registry] db in
                    try Self.work(collection: collection, sort: sort, ascending: ascending, registry: registry, in: db)
                }
            } catch {
                log.log("library refresh could not build its work list - \(error)", category: "refresh")
                return
            }

            guard !work.isEmpty else { return }
            total = work.count
            log.log("library refresh walking \(work.count) series", category: "refresh")

            await withTaskGroup(of: Result.self) { group in
                var pending = work.makeIterator()

                for _ in 0..<min(Limits.width, work.count) {
                    guard let series = pending.next() else { break }
                    active.insert(series.id)
                    current = series.title
                    group.addTask { [refresher] in await Self.check(series, with: refresher) }
                }

                while let result = await group.next() {
                    active.remove(result.id)
                    completed += 1
                    failures += result.failures

                    guard !Task.isCancelled else { continue }

                    if let series = pending.next() {
                        active.insert(series.id)
                        current = series.title
                        group.addTask { [refresher] in await Self.check(series, with: refresher) }
                    }
                }
            }
        }

        nonisolated private static func check(_ series: Series, with refresher: Refresh) async -> Result {
            await withTaskGroup(of: Bool.self) { group in
                for origin in series.origins {
                    group.addTask {
                        let outcome = await refresher.chapters(
                            source: origin.source,
                            seriesSlug: origin.slug,
                            originId: origin.id
                        )
                        if case .failed = outcome { return true }
                        return false
                    }
                }

                var failures = 0
                for await failed in group where failed { failures += 1 }
                return Result(id: series.id, failures: failures)
            }
        }

        private struct Result: Sendable {
            let id: Int64
            let failures: Int
        }
    }
}

// MARK: - Work list

extension Compositor.LibraryRefresh {
    fileprivate struct Series: Sendable {
        let id: Int64
        let title: String
        let origins: [Origin]
    }

    fileprivate struct Origin: Sendable {
        let id: OriginRecord.ID
        let slug: String
        let source: Source
    }

    private struct Row: Decodable, FetchableRecord {
        let seriesId: Int64
        let title: String
        let originId: Int64
        let originSlug: String
        let sourceSlug: String
    }

    fileprivate static func work(
        collection: CollectionRecord.ID?,
        sort: LibrarySort,
        ascending: Bool,
        registry: Compositor.Registry,
        in db: Database
    ) throws -> [Series] {
        let ordering = "e.\(column(for: sort)) \(ascending ? "ASC" : "DESC")"
        let scope = collection == nil ? "" : """
            AND EXISTS(
                SELECT 1 FROM \(SeriesCollectionRecord.databaseTableName) sc
                WHERE sc.\(SeriesCollectionRecord.Columns.seriesId.name) = e.\(EntryView.Columns.seriesId.name)
                  AND sc.\(SeriesCollectionRecord.Columns.collectionId.name) = ?
            )
            """

        let sql = """
            SELECT
                e.\(EntryView.Columns.seriesId.name) AS seriesId,
                e.\(EntryView.Columns.title.name) AS title,
                o.id AS originId,
                o.\(OriginRecord.Columns.slug.name) AS originSlug,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug
            FROM \(EntryView.databaseTableName) e
            JOIN \(OriginRecord.databaseTableName) o
              ON o.\(OriginRecord.Columns.seriesId.name) = e.\(EntryView.Columns.seriesId.name)
            JOIN \(SourceRecord.databaseTableName) src
              ON src.id = o.\(OriginRecord.Columns.sourceId.name)
            WHERE e.\(EntryView.Columns.inLibrary.name) = 1
              AND src.\(SourceRecord.Columns.installed.name) = 1
              AND src.\(SourceRecord.Columns.disabled.name) = 0
              \(scope)
            ORDER BY \(ordering), e.\(EntryView.Columns.seriesId.name) ASC,
                     o.\(OriginRecord.Columns.priority.name) ASC, o.id ASC
            """

        let rows = try Row.fetchAll(
            db,
            sql: sql,
            arguments: collection.map { StatementArguments([$0.rawValue]) } ?? StatementArguments()
        )

        var series: [Series] = []
        var currentId: Int64?
        var currentTitle = ""
        var origins: [Origin] = []

        func flush() {
            guard let id = currentId, !origins.isEmpty else { return }
            series.append(Series(id: id, title: currentTitle, origins: origins))
        }

        for row in rows {
            if row.seriesId != currentId {
                flush()
                currentId = row.seriesId
                currentTitle = row.title
                origins = []
            }

            guard let source = registry.source(slug: row.sourceSlug) else { continue }
            origins.append(
                Origin(id: OriginRecord.ID(rawValue: row.originId), slug: row.originSlug, source: source)
            )
        }
        flush()

        return series
    }

    private static func column(for sort: LibrarySort) -> String {
        switch sort {
        case .added: EntryView.Columns.addedDate.name
        case .updated: EntryView.Columns.updatedDate.name
        case .lastRead: EntryView.Columns.lastReadDate.name
        case .unread: EntryView.Columns.unreadCount.name
        case .title: EntryView.Columns.title.name
        }
    }
}
