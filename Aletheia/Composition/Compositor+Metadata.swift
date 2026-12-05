//
//  Compositor+Metadata.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import BackgroundTasks
import Foundation
import GRDB
import Observation
import Tagged
import UIKit

extension Compositor {
    @MainActor
    @Observable
    final class Metadata {
        private let database: DatabaseClient
        private let registry: Registry
        private let refresher: Refresh
        private let trackers: Trackers
        private let log: AppLog

        private(set) var total = 0
        private(set) var completed = 0
        private(set) var updated = 0
        private(set) var failures = 0

        private var run: Task<Void, Never>?
        @ObservationIgnored private var automatic = false
        @ObservationIgnored private var failureLog = AppLog.Failures()

        var isRunning: Bool { run != nil }

        private enum Limits {
            static let width = 6
        }

        nonisolated init(
            database: DatabaseClient,
            registry: Registry,
            refresher: Refresh,
            trackers: Trackers,
            log: AppLog = .shared
        ) {
            self.database = database
            self.registry = registry
            self.refresher = refresher
            self.trackers = trackers
            self.log = log
        }

        func start(series: Set<SeriesRecord.ID>? = nil, automatic: Bool = false) {
            guard run == nil else { return }
            self.automatic = automatic
            total = 0
            completed = 0
            updated = 0
            failures = 0
            failureLog = AppLog.Failures()

            run = Task { [weak self] in
                await self?.walk(series: series)
                if let self, !Task.isCancelled { await self.report() }
                self?.finish(stamping: series == nil)
            }
        }

        func cancel() {
            guard isRunning else { return }
            log.log("metadata run cancelled at \(completed) of \(total)", category: .metadata)
            run?.cancel()
        }

        private func finish(stamping: Bool) {
            failureLog.finish(category: .metadata, log: log)
            if !Task.isCancelled {
                log.log(
                    "metadata done: \(completed) checked, \(updated) updated, \(failures) failed",
                    category: .metadata
                )
            }
            if stamping { stamp() }
            run = nil
            total = 0
        }

        private func report() async {
            guard UIApplication.shared.applicationState != .active else { return }
            await Notifier.metadataRefreshed(
                updated: updated, series: completed, failures: failures)
        }

        private func walk(series scope: Set<SeriesRecord.ID>?) async {
            let work: [Series]
            do {
                let all = try await database.reader.read { [registry] db in
                    try Self.work(registry: registry, in: db)
                }
                work =
                    scope.map { scope in
                        all.filter { scope.contains(SeriesRecord.ID(rawValue: $0.id)) }
                    } ?? all
            } catch {
                log.log(
                    "metadata refresh could not build its work list - \(error)",
                    level: .error,
                    category: .metadata
                )
                return
            }

            guard !work.isEmpty else { return }
            total = work.count
            log.log("metadata refresh walking \(work.count) series", category: .metadata)

            await withTaskGroup(of: Void.self) { group in
                var pending = work
                func take() -> Series? { pending.isEmpty ? nil : pending.removeFirst() }

                for _ in 0..<min(Limits.width, work.count) {
                    guard let series = take() else { break }
                    group.addTask { [weak self] in await self?.check(series) }
                }

                while await group.next() != nil {
                    completed += 1
                    guard !Task.isCancelled else { continue }
                    if let series = take() {
                        group.addTask { [weak self] in await self?.check(series) }
                    }
                }
            }
        }

        private func check(_ series: Series) async {
            for origin in series.origins {
                guard let source = registry.source(slug: origin.sourceSlug) else { continue }
                let outcome = await refresher.metadata(
                    source: source,
                    seriesSlug: origin.slug,
                    originId: origin.id,
                    failureLog: failureLog
                )
                record(outcome)
            }

            for link in series.trackers {
                let outcome = await trackers.refreshMetadata(link, failureLog: failureLog)
                record(outcome)
            }
        }

        private func record(_ outcome: MetadataOutcome) {
            switch outcome {
            case .updated: updated += 1
            case .failed: failures += 1
            case .unchanged, .cancelled: break
            }
        }

        // MARK: The schedule

        private func stamp() {
            UserDefaults.standard.set(Date.now, forKey: Preferences.Key.metadataRefreshedDate)
            schedule()
        }

        func schedule(asap: Bool = false) {
            let interval =
                MetadataRefreshInterval(
                    rawValue: UserDefaults.standard.string(
                        forKey: Preferences.Key.metadataRefreshInterval) ?? ""
                ) ?? Preferences.Default.metadataRefreshInterval

            #if targetEnvironment(simulator)
                log.log(
                    "scheduled metadata refresh skipped - the simulator never accepts one",
                    category: .metadata)
            #else
                BGTaskScheduler.shared.cancel(
                    taskRequestWithIdentifier: Constants.Tasks.scheduledMetadataRefresh)

                guard let seconds = interval.seconds else {
                    log.log(
                        "scheduled metadata refresh cancelled - automatic checks are off",
                        category: .metadata)
                    return
                }

                let request = BGProcessingTaskRequest(
                    identifier: Constants.Tasks.scheduledMetadataRefresh)
                request.requiresNetworkConnectivity = true
                request.requiresExternalPower = false
                request.earliestBeginDate = asap ? nil : anchor.addingTimeInterval(seconds)

                do {
                    try BGTaskScheduler.shared.submit(request)
                    log.log(
                        "scheduled metadata refresh armed - \(request.earliestBeginDate.map { "no earlier than \($0.formatted())" } ?? "at the system's next opportunity")",
                        category: .metadata
                    )
                } catch {
                    log.log(
                        "scheduled metadata refresh not accepted - \(error)", category: .metadata)
                }
            #endif
        }

        func catchUp() {
            #if targetEnvironment(simulator)
                log.log(
                    "automatic metadata catch-up skipped on the simulator", category: .metadata)
            #else
                let defaults = UserDefaults.standard
                let interval =
                    MetadataRefreshInterval(
                        rawValue: defaults.string(
                            forKey: Preferences.Key.metadataRefreshInterval) ?? ""
                    ) ?? Preferences.Default.metadataRefreshInterval

                guard let seconds = interval.seconds, !isRunning else { return }

                guard
                    let last = defaults.object(forKey: Preferences.Key.metadataRefreshedDate)
                        as? Date
                else {
                    defaults.set(Date.now, forKey: Preferences.Key.metadataRefreshedDate)
                    schedule()
                    return
                }

                guard Date.now >= last.addingTimeInterval(seconds) else { return }

                log.log("automatic metadata refresh was due - running now", category: .metadata)
                start(automatic: true)
            #endif
        }

        private var anchor: Date {
            UserDefaults.standard.object(forKey: Preferences.Key.metadataRefreshedDate) as? Date
                ?? .now
        }

        // MARK: The background task

        func adopt(_ task: BGTask) {
            task.expirationHandler = { [weak self] in Task { @MainActor in self?.cancel() } }
            start(automatic: true)

            Task { @MainActor [weak self] in
                guard let self else { return task.setTaskCompleted(success: false) }
                for await running in Observations({ self.isRunning }) where !running { break }
                task.setTaskCompleted(success: true)
            }
        }
    }
}

// MARK: - The work list

extension Compositor.Metadata {
    fileprivate struct Series: Sendable {
        let id: Int64
        let origins: [Origin]
        let trackers: [SeriesTrackerRecord]
    }

    fileprivate struct Origin: Sendable {
        let id: OriginRecord.ID
        let slug: String
        let sourceSlug: String
    }

    private struct Row: Decodable, FetchableRecord {
        let seriesId: Int64
        let originId: Int64
        let originSlug: String
        let sourceSlug: String
    }

    nonisolated fileprivate static func work(
        registry: Compositor.Registry,
        in db: Database
    ) throws -> [Series] {
        let skips = Skips.stored.clauses

        let originSQL = """
            SELECT
                e.\(EntryView.Columns.seriesId.name) AS seriesId,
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
              \(skips)
            ORDER BY (
                SELECT MIN(m.\(MetadataRecord.Columns.fetchedDate.name))
                FROM \(MetadataRecord.databaseTableName) m
                WHERE m.\(MetadataRecord.Columns.seriesId.name) = e.\(EntryView.Columns.seriesId.name)
            ) ASC, e.\(EntryView.Columns.seriesId.name) ASC
            """

        let rows = try Row.fetchAll(db, sql: originSQL)

        var origins: [Int64: [Origin]] = [:]
        var order: [Int64] = []

        for row in rows {
            guard registry.source(slug: row.sourceSlug) != nil else { continue }
            if origins[row.seriesId] == nil { order.append(row.seriesId) }
            origins[row.seriesId, default: []].append(
                Origin(
                    id: OriginRecord.ID(rawValue: row.originId), slug: row.originSlug,
                    sourceSlug: row.sourceSlug)
            )
        }

        let libraryIds = Set(
            try Int64.fetchAll(
                db,
                sql: """
                    SELECT e.\(EntryView.Columns.seriesId.name)
                    FROM \(EntryView.databaseTableName) e
                    WHERE e.\(EntryView.Columns.inLibrary.name) = 1
                      \(skips)
                    """
            )
        )

        var trackers: [Int64: [SeriesTrackerRecord]] = [:]
        for link in try SeriesTrackerRecord.fetchAll(db) {
            let seriesId = link.seriesId.rawValue
            guard libraryIds.contains(seriesId) else { continue }
            if origins[seriesId] == nil && trackers[seriesId] == nil { order.append(seriesId) }
            trackers[seriesId, default: []].append(link)
        }

        return order.map { id in
            Series(id: id, origins: origins[id] ?? [], trackers: trackers[id] ?? [])
        }
    }

    fileprivate struct Skips: Sendable {
        var completed = false
        var unread = false
        var notStarted = false

        static var stored: Skips {
            let defaults = UserDefaults.standard
            return Skips(
                completed: defaults.bool(forKey: Preferences.Key.metadataSkipCompleted),
                unread: defaults.bool(forKey: Preferences.Key.metadataSkipUnread),
                notStarted: defaults.bool(forKey: Preferences.Key.metadataSkipNotStarted)
            )
        }

        var clauses: String {
            var parts: [String] = []

            if completed {
                parts.append(
                    "AND e.\(EntryView.Columns.status.name) != '\(Status.completed.rawValue)'")
                parts.append(
                    "AND e.\(EntryView.Columns.publication.name) != '\(Publication.Completed.rawValue)'"
                )
            }

            if unread {
                parts.append("AND e.\(EntryView.Columns.unreadCount.name) = 0")
            }

            if notStarted {
                parts.append(
                    "AND e.\(EntryView.Columns.lastReadDate.name) > '1970-01-01 00:00:00.000'")
            }

            return parts.joined(separator: "\n              ")
        }
    }
}
