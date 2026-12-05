//
//  Compositor+Refresh.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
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
    final class Refresh {
        private let database: DatabaseClient
        private let registry: Registry
        private let worker: OriginRefresher
        private let log: AppLog

        private(set) var scope: String?
        private(set) var completed = 0
        private(set) var total = 0
        private(set) var failures = 0
        private(set) var skipped = 0

        private(set) var active: Set<Int64> = []
        private(set) var queued: Set<Int64> = []

        private(set) var checking: [Entry] = []
        private(set) var checked: [Entry] = []

        struct Entry: Identifiable, Equatable {
            let id: Int64
            let title: String
            var outcome: Outcome?

            enum Outcome: Equatable {
                case found(Int)
                case upToDate
                case failed
            }
        }

        private var fetching: [Int64: Int] = [:]

        func isChecking(origin: Int64) -> Bool {
            fetching[origin] != nil
        }

        func isChecking(series: Int64) -> Bool {
            active.contains(series)
        }

        func isQueued(series: Int64) -> Bool {
            queued.contains(series)
        }

        private var run: Task<Void, Never>?
        @ObservationIgnored private var failureLog = AppLog.Failures()

        @ObservationIgnored private lazy var task = ContinuedTask(
            identifier: Constants.Tasks.refresh,
            log: log,
            tick: { [weak self] in
                guard let self, self.isRunning, self.total > 0 else { return nil }
                let scale = Int64(self.total) * Limits.scale
                return ContinuedTask.Tick(
                    done: min(
                        Int64(self.completed) * Limits.scale + self.drift.values.reduce(0, +), scale
                    ),
                    total: scale,
                    subtitle: "\(self.completed) of \(self.total)"
                )
            },
            drift: { [weak self] in
                guard let self else { return }
                for id in self.active {
                    let current = self.drift[id] ?? 0
                    self.drift[id] = current + (Limits.ceiling - current) / 4
                }
            }
        )
        @ObservationIgnored private var added = 0
        @ObservationIgnored private var touched = 0
        @ObservationIgnored private var automatic = false
        @ObservationIgnored private var hosted = false
        @ObservationIgnored private var pending: [Series] = []
        @ObservationIgnored private var drift: [Int64: Int64] = [:]

        var isRunning: Bool { run != nil }

        #if DEBUG
            func seedDemo() {
                guard run == nil else { return }

                checking = [
                    Entry(id: 9001, title: "Potion Witch", outcome: nil),
                    Entry(id: 9002, title: "Tower of Dawn", outcome: nil),
                ]
                checked = [
                    Entry(id: 9003, title: "Night Archivist", outcome: .found(2)),
                    Entry(id: 9004, title: "Quiet Garden", outcome: .upToDate),
                    Entry(id: 9005, title: "Glass Kingdom", outcome: .failed),
                ]
                active = [9001, 9002]
                queued = [9006, 9007]
                total = 7
                completed = 3
                failures = 1
                run = Task { try? await Task.sleep(for: .seconds(1_000_000)) }
            }
        #endif

        private enum Limits {
            static let startTimeout: Duration = .seconds(10)

            static let width = 6

            static let scale: Int64 = 1000

            static let ceiling: Int64 = 900
        }

        nonisolated init(
            database: DatabaseClient,
            registry: Registry,
            log: AppLog = .shared
        ) {
            self.database = database
            self.registry = registry
            self.worker = OriginRefresher(database: database, log: log)
            self.log = log
        }

        // MARK: One origin

        func chapters(
            source: Source,
            seriesSlug: String,
            originId: OriginRecord.ID,
            failureLog: AppLog.Failures? = nil
        ) async -> OriginRefresher.Outcome {
            mark(originId.rawValue, by: 1)
            defer { mark(originId.rawValue, by: -1) }

            return await worker.chapters(
                source: source, seriesSlug: seriesSlug, originId: originId, failureLog: failureLog)
        }

        func join(originId: OriginRecord.ID) async -> OriginRefresher.Outcome? {
            mark(originId.rawValue, by: 1)
            defer { mark(originId.rawValue, by: -1) }

            return await worker.join(originId: originId)
        }

        private func mark(_ origin: Int64, by delta: Int) {
            let count = (fetching[origin] ?? 0) + delta
            fetching[origin] = count > 0 ? count : nil
        }

        func metadata(
            source: Source, seriesSlug: String, originId: OriginRecord.ID,
            failureLog: AppLog.Failures? = nil
        ) async
            -> MetadataOutcome
        {
            await worker.metadata(
                source: source, seriesSlug: seriesSlug, originId: originId, failureLog: failureLog)
        }

        // MARK: The library walk

        func start(
            series: Set<SeriesRecord.ID>? = nil,
            named name: String? = nil,
            automatic: Bool = false
        ) {
            guard run == nil else { return }
            self.automatic = automatic

            let order: Order
            if automatic {
                order = .rotation
            } else {
                let sort =
                    LibrarySort(
                        rawValue: UserDefaults.standard.string(forKey: Preferences.Key.librarySort)
                            ?? ""
                    ) ?? Preferences.Default.librarySort
                let ascending =
                    UserDefaults.standard.object(forKey: Preferences.Key.librarySortAscending)
                    as? Bool
                    ?? Preferences.Default.librarySortAscending
                order = .library(sort, ascending: ascending)
            }

            scope = name
            completed = 0
            total = 0
            failures = 0
            failureLog = AppLog.Failures()
            skipped = 0
            added = 0
            touched = 0
            checking = []
            checked = []

            run = Task { [weak self] in
                await self?.walk(series: series, order: order)

                if !Task.isCancelled { await self?.report() }

                self?.finish()
            }

            if !automatic { submit(named: name) }
        }

        func cancel() {
            guard isRunning else { return }
            log.log("run cancelled at \(completed) of \(total)", category: .refresh)
            run?.cancel()
            Task { [worker] in await worker.cancelAll() }
        }

        private func finish() {
            failureLog.finish(category: .refresh, log: log)
            if !Task.isCancelled {
                log.log(
                    "refresh done: \(completed) checked, +\(added) new, \(failures) failed, \(skipped) skipped",
                    category: .refresh
                )
            }
            stamp()
            drift = [:]
            run = nil
            pending = []
            active = []
            queued = []
            checking = []
            checked = []
            scope = nil
            total = 0

            task.finish()
        }

        private func report() async {
            guard UIApplication.shared.applicationState != .active else { return }
            guard added > 0 || automatic else { return }

            await Notifier.refreshed(
                added: added,
                series: touched,
                checked: completed,
                failures: failures,
                skipped: skipped
            )
        }

        private func walk(series: Set<SeriesRecord.ID>?, order: Order) async {
            let work: [Series]
            do {
                let result = try await database.reader.read { [registry] db in
                    try Self.work(series: series, order: order, registry: registry, in: db)
                }
                work = result.series
                skipped = result.skipped
            } catch {
                log.log(
                    "library refresh could not build its work list - \(error)", level: .error,
                    category: .refresh)
                return
            }

            guard !work.isEmpty else { return }
            total = work.count
            queued = Set(work.map(\.id))
            log.log("library refresh walking \(work.count) series", category: .refresh)

            await withTaskGroup(of: Completion.self) { group in
                pending = work

                for _ in 0..<min(Limits.width, work.count) {
                    guard let series = take() else { break }
                    dispatch(series)
                    group.addTask { [worker, failureLog] in
                        await Self.check(series, with: worker, failureLog: failureLog)
                    }
                }

                while let result = await group.next() {
                    active.remove(result.id)
                    drift[result.id] = nil
                    completed += 1
                    failures += result.failures
                    added += result.added
                    if result.added > 0 { touched += 1 }
                    settle(result)
                    advance()

                    guard !Task.isCancelled else { continue }

                    if let series = take() {
                        dispatch(series)
                        group.addTask { [worker, failureLog] in
                            await Self.check(series, with: worker, failureLog: failureLog)
                        }
                    }
                }
            }
        }

        private func take() -> Series? {
            pending.isEmpty ? nil : pending.removeFirst()
        }

        func dequeue(series id: Int64) {
            guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
            pending.remove(at: index)
            queued.remove(id)
            completed += 1
            advance()
            log.log("series \(id) refreshed elsewhere", level: .debug, category: .refresh)
        }

        private func dispatch(_ series: Series) {
            queued.remove(series.id)
            active.insert(series.id)
            drift[series.id] = 0
            checking.append(Entry(id: series.id, title: series.title))
            advance()
        }

        private func settle(_ result: Completion) {
            guard let index = checking.firstIndex(where: { $0.id == result.id }) else { return }
            var entry = checking.remove(at: index)
            entry.outcome =
                result.added > 0 ? .found(result.added) : result.failures > 0 ? .failed : .upToDate
            checked.append(entry)
        }

        // MARK: The schedule

        private func stamp() {
            let defaults = UserDefaults.standard
            defaults.set(Date.now, forKey: Preferences.Key.refreshedDate)
            if automatic {
                defaults.set(Date.now, forKey: Preferences.Key.refreshedAutomaticallyDate)
            }
            automatic = false

            if !hosted { schedule() }
        }

        func schedule(asap: Bool = false) {
            let automatic = UserDefaults.standard.bool(forKey: Preferences.Key.refreshAutomatic)

            #if targetEnvironment(simulator)
                log.log(
                    "scheduled refresh skipped - the simulator never accepts one",
                    category: .refresh)
            #else
                BGTaskScheduler.shared.cancel(
                    taskRequestWithIdentifier: Constants.Tasks.scheduledRefresh)
                guard automatic else {
                    log.log(
                        "scheduled refresh cancelled - automatic checks are off",
                        category: .refresh)
                    return
                }

                let request = BGProcessingTaskRequest(identifier: Constants.Tasks.scheduledRefresh)
                request.requiresNetworkConnectivity = true
                request.requiresExternalPower = false
                request.earliestBeginDate =
                    asap ? nil : anchor.addingTimeInterval(Constants.Refresh.automaticInterval)

                do {
                    try BGTaskScheduler.shared.submit(request)
                    log.log(
                        "scheduled refresh armed - \(request.earliestBeginDate.map { "no earlier than \($0.formatted())" } ?? "at the system's next opportunity")",
                        category: .refresh
                    )
                } catch {
                    log.log("scheduled refresh not accepted - \(error)", category: .refresh)
                }
            #endif
        }

        func catchUp() {
            #if targetEnvironment(simulator)
                log.log(
                    "automatic refresh catch-up skipped on the simulator", category: .refresh)
            #else
                let defaults = UserDefaults.standard
                guard defaults.bool(forKey: Preferences.Key.refreshAutomatic), !isRunning else {
                    return
                }

                guard
                    let last = defaults.object(forKey: Preferences.Key.refreshedAutomaticallyDate)
                        as? Date
                else {
                    defaults.set(Date.now, forKey: Preferences.Key.refreshedAutomaticallyDate)
                    schedule()
                    return
                }

                let due = last.addingTimeInterval(Constants.Refresh.automaticInterval)
                guard Date.now >= due else { return }

                log.log(
                    "automatic refresh was due \(due.formatted()) - running now", category: .refresh
                )
                start(automatic: true)
            #endif
        }

        private var anchor: Date {
            UserDefaults.standard.object(forKey: Preferences.Key.refreshedAutomaticallyDate)
                as? Date ?? .now
        }

        // MARK: The background task

        func register() {
            task.register { [weak self] in self?.cancel() }
        }

        func adopt(_ task: BGTask) {
            task.expirationHandler = { [weak self] in Task { @MainActor in self?.cancel() } }
            hosted = true
            start(automatic: true)

            Task { @MainActor [weak self] in
                guard let self else { return task.setTaskCompleted(success: false) }

                for await running in Observations({ self.isRunning }) where !running { break }

                task.setTaskCompleted(success: true)
                self.hosted = false
                self.schedule()
            }
        }

        #if DEBUG
            // MARK: Rehearsal

            func rehearse() async {
                guard !isRunning else { return }
                guard UserDefaults.standard.bool(forKey: Preferences.Key.refreshAutomatic) else {
                    log.log(
                        "rehearsal skipped - automatic checks are off", level: .debug,
                        category: .refresh)
                    return
                }

                let app = UIApplication.shared
                var assertion = UIBackgroundTaskIdentifier.invalid

                assertion = app.beginBackgroundTask(withName: "refresh.rehearsal") {
                    guard assertion != .invalid else { return }
                    app.endBackgroundTask(assertion)
                    assertion = .invalid
                }

                let budget = app.backgroundTimeRemaining
                let allowance = budget > 1e6 ? "unbounded" : "\(Int(budget))s"
                schedule()

                log.log(
                    "rehearsal armed - firing in 5s, assertion allows \(allowance)",
                    level: .debug, category: .refresh)

                try? await Task.sleep(for: .seconds(5))

                let pending = await BGTaskScheduler.shared.pendingTaskRequests()
                guard pending.contains(where: { $0.identifier == Constants.Tasks.scheduledRefresh })
                else {
                    log.log(
                        "rehearsal - nothing pending to launch, is the interval set?",
                        level: .debug,
                        category: .refresh
                    )
                    if assertion != .invalid { app.endBackgroundTask(assertion) }
                    return
                }

                let scheduler = BGTaskScheduler.shared
                let hook = NSSelectorFromString("_simulateLaunchForTaskWithIdentifier:")

                if scheduler.responds(to: hook) {
                    log.log("rehearsal firing a simulated launch", category: .refresh)
                    _ = scheduler.perform(hook, with: Constants.Tasks.scheduledRefresh)
                } else {
                    log.log(
                        "rehearsal - no simulate hook, starting the walk directly", level: .debug,
                        category: .refresh)
                    start(automatic: true)
                }

                await withTaskGroup(of: Void.self) { group in
                    group.addTask { @MainActor in
                        for await running in Observations({ self.isRunning }) where running {
                            return
                        }
                    }
                    group.addTask { try? await Task.sleep(for: Limits.startTimeout) }

                    await group.next()
                    group.cancelAll()
                }

                guard isRunning else {
                    log.log(
                        "rehearsal - the launch never produced a run", level: .debug,
                        category: .refresh)
                    if assertion != .invalid { app.endBackgroundTask(assertion) }
                    return
                }

                log.log(
                    "rehearsal - run started, holding the assertion open", level: .debug,
                    category: .refresh)

                var elapsed = 0
                var walked = 0
                while isRunning {
                    if total > 0 { walked = total }

                    try? await Task.sleep(for: .seconds(1))
                    elapsed += 1

                    if elapsed % 10 == 0 {
                        let stuck = await worker.outstanding()
                        log.log(
                            "rehearsal at \(elapsed)s - \(completed)/\(max(walked, total)) done, \(queued.count) queued, waiting on [\(stuck.joined(separator: ", "))]",
                            category: .refresh
                        )
                    }

                    if elapsed >= 300 {
                        log.log(
                            "rehearsal giving up after 5m - cancelling", level: .debug,
                            category: .refresh)
                        cancel()
                        break
                    }
                }

                let left = app.backgroundTimeRemaining
                log.log(
                    "rehearsal over at \(completed) of \(walked) after \(elapsed)s, \(left > 1e6 ? "unbounded" : "\(Int(left))s") left",
                    category: .refresh
                )

                if assertion != .invalid {
                    app.endBackgroundTask(assertion)
                    assertion = .invalid
                }
            }
        #endif

        private func submit(named name: String?) {
            task.submit(
                title: name.map { "Updating \($0)" } ?? "Updating Library",
                subtitle: "Checking for new chapters"
            )
        }

        private func advance() {
            task.advance()
        }

        nonisolated private static func check(
            _ series: Series, with worker: OriginRefresher,
            failureLog: AppLog.Failures
        ) async
            -> Completion
        {
            await withTaskGroup(of: OriginRefresher.Outcome.self) { group in
                for origin in series.origins {
                    group.addTask {
                        await worker.chapters(
                            source: origin.source,
                            seriesSlug: origin.slug,
                            originId: origin.id,
                            failureLog: failureLog
                        )
                    }
                }

                var failures = 0
                var added = 0
                for await outcome in group {
                    if case .failed = outcome { failures += 1 }
                    added += outcome.count
                }
                return Completion(id: series.id, failures: failures, added: added)
            }
        }

        private struct Completion: Sendable {
            let id: Int64
            let failures: Int
            let added: Int
        }
    }
}

// MARK: - The work list

extension Compositor.Refresh {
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

    nonisolated fileprivate static func work(
        series: Set<SeriesRecord.ID>?,
        order: Order,
        registry: Compositor.Registry,
        in db: Database
    ) throws -> (series: [Series], skipped: Int) {
        let ordering = order.clause
        let skips = Skips.stored

        let scope: String
        let scopeArguments: StatementArguments
        if let series, !series.isEmpty {
            scope = """
                AND e.\(EntryView.Columns.seriesId.name)
                    IN (\(databaseQuestionMarks(count: series.count)))
                """
            scopeArguments = StatementArguments(series.map(\.rawValue))
        } else {
            scope = ""
            scopeArguments = StatementArguments()
        }

        let collectionSkip =
            series == nil
            ? """
            AND NOT EXISTS (
                  SELECT 1
                  FROM \(SeriesCollectionRecord.databaseTableName) sc
                  JOIN \(CollectionRecord.databaseTableName) c
                    ON c.id = sc.\(SeriesCollectionRecord.Columns.collectionId.name)
                  WHERE sc.\(SeriesCollectionRecord.Columns.seriesId.name)
                        = e.\(EntryView.Columns.seriesId.name)
                    AND c.\(CollectionRecord.Columns.skipChapterUpdates.name) = 1
              )
            """
            : ""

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
              \(collectionSkip)
              \(skips.clauses)
            ORDER BY \(ordering), e.\(EntryView.Columns.seriesId.name) ASC,
                     o.\(OriginRecord.Columns.priority.name) ASC, o.id ASC
            """

        let rows = try Row.fetchAll(db, sql: sql, arguments: scopeArguments + skips.arguments)

        let eligible =
            try Int.fetchOne(
                db,
                sql: """
                    SELECT COUNT(DISTINCT e.\(EntryView.Columns.seriesId.name))
                    FROM \(EntryView.databaseTableName) e
                    JOIN \(OriginRecord.databaseTableName) o
                      ON o.\(OriginRecord.Columns.seriesId.name) = e.\(EntryView.Columns.seriesId.name)
                    JOIN \(SourceRecord.databaseTableName) src
                      ON src.id = o.\(OriginRecord.Columns.sourceId.name)
                    WHERE e.\(EntryView.Columns.inLibrary.name) = 1
                      AND src.\(SourceRecord.Columns.installed.name) = 1
                      AND src.\(SourceRecord.Columns.disabled.name) = 0
                      \(scope)
                    """,
                arguments: scopeArguments
            ) ?? 0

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
                Origin(
                    id: OriginRecord.ID(rawValue: row.originId), slug: row.originSlug,
                    source: source)
            )
        }
        flush()

        return (series, max(0, eligible - series.count))
    }

    enum Order: Sendable {
        case library(LibrarySort, ascending: Bool)
        case rotation

        var clause: String {
            switch self {
            case .library(let sort, let ascending):
                "e.\(column(for: sort)) \(ascending ? "ASC" : "DESC")"

            case .rotation:
                """
                (SELECT MIN(o2.\(OriginRecord.Columns.fetchAttemptedDate.name))
                 FROM \(OriginRecord.databaseTableName) o2
                 WHERE o2.\(OriginRecord.Columns.seriesId.name) = e.\(EntryView.Columns.seriesId.name)) ASC
                """
            }
        }
    }

    struct Skips: Sendable {
        var completed = false
        var unread = false
        var notStarted = false
        var recentInterval = SkipRecentInterval.off

        static var stored: Skips {
            let defaults = UserDefaults.standard
            let recent =
                defaults.string(forKey: Preferences.Key.refreshSkipRecentInterval)
                .flatMap(SkipRecentInterval.init(rawValue:))
                ?? Preferences.Default.refreshSkipRecentInterval

            return Skips(
                completed: defaults.bool(forKey: Preferences.Key.refreshSkipCompleted),
                unread: defaults.bool(forKey: Preferences.Key.refreshSkipUnread),
                notStarted: defaults.bool(forKey: Preferences.Key.refreshSkipNotStarted),
                recentInterval: recent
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

            if recentInterval.days != nil {
                parts.append("AND o.\(OriginRecord.Columns.chaptersFetchedDate.name) < ?")
            }

            return parts.joined(separator: "\n              ")
        }

        var arguments: StatementArguments {
            guard let days = recentInterval.days else { return StatementArguments() }
            return StatementArguments([Date.now.addingTimeInterval(-Double(days) * 86400)])
        }
    }

    nonisolated private static func column(for sort: LibrarySort) -> String {
        switch sort {
        case .added: EntryView.Columns.addedDate.name
        case .updated: EntryView.Columns.updatedDate.name
        case .lastRead: EntryView.Columns.lastReadDate.name
        case .unread: EntryView.Columns.unreadCount.name
        case .title: EntryView.Columns.title.name
        }
    }
}

// MARK: - The worker

actor OriginRefresher {
    private let database: DatabaseClient
    private let log: AppLog
    private var inFlight: [OriginRecord.ID: Task<Outcome, Never>] = [:]
    private var started: [OriginRecord.ID: Date] = [:]

    init(database: DatabaseClient, log: AppLog = .shared) {
        self.database = database
        self.log = log
    }

    enum Outcome: Equatable, Sendable {
        case added(new: Int, found: Int)
        case unchanged
        case failed(String)
        case cancelled

        var count: Int {
            if case .added(let new, let found) = self { new + found } else { 0 }
        }
    }

    func chapters(
        source: Source,
        seriesSlug: String,
        originId: OriginRecord.ID,
        failureLog: AppLog.Failures? = nil
    ) async -> Outcome {
        if let existing = inFlight[originId] {
            log.log(
                "origin \(originId.rawValue) already in flight, joining", level: .debug,
                category: .refresh)
            return await existing.value
        }

        log.log(
            "origin \(originId.rawValue) (\(source.descriptor.slug)) starting", level: .debug,
            category: .refresh)
        started[originId] = Date.now

        let task = Task { [weak self] in
            guard let self else { return Outcome.failed("Refresh was cancelled.") }
            let outcome = await self.perform(
                source: source, seriesSlug: seriesSlug, originId: originId, failureLog: failureLog)
            await self.finish(originId)
            return outcome
        }
        inFlight[originId] = task

        return await task.value
    }

    func outstanding() -> [String] {
        let now = Date.now
        return inFlight.keys
            .map { ($0, now.timeIntervalSince(started[$0] ?? now)) }
            .sorted { $0.1 > $1.1 }
            .map { "origin \($0.0.rawValue) (\(Int($0.1))s)" }
    }

    func metadata(
        source: Source, seriesSlug: String, originId: OriginRecord.ID,
        failureLog: AppLog.Failures? = nil
    ) async
        -> MetadataOutcome
    {
        do {
            let detail = try await source.details(seriesSlug: seriesSlug)
            let changed = try await database.writer.write { db in
                try Self.write(detail, for: originId, source: source.descriptor.slug, in: db)
            }
            return changed ? .updated : .unchanged
        } catch is CancellationError {
            return .cancelled
        } catch NetworkError.cancelled {
            return .cancelled
        } catch {
            let failure = Failure(error, fallback: "Couldn't Refresh Details")
            let reason = failure.message.isEmpty ? failure.title : failure.message
            if Failure.isCancellation(error) { return .cancelled }
            let message: AppLog.Message =
                "origin \(originId.rawValue) metadata refresh failed - \(error)"
            if let failureLog {
                failureLog.record(message, category: .metadata, log: log)
            } else {
                log.log(message, category: .metadata)
            }
            return .failed(reason)
        }
    }

    func join(originId: OriginRecord.ID) async -> Outcome? {
        guard let existing = inFlight[originId] else { return nil }
        return await existing.value
    }

    func cancel(originId: OriginRecord.ID) {
        inFlight[originId]?.cancel()
    }

    func cancelAll() {
        for task in inFlight.values { task.cancel() }
    }

    private func finish(_ originId: OriginRecord.ID) {
        inFlight[originId] = nil
        started[originId] = nil
    }

    private func perform(
        source: Source,
        seriesSlug: String,
        originId: OriginRecord.ID,
        failureLog: AppLog.Failures?
    ) async -> Outcome {
        let failures = failureLog ?? AppLog.Failures()
        do {
            let stored = try await database.reader.read { db in
                try ChapterRecord
                    .filter(ChapterRecord.Columns.originId == originId.rawValue)
                    .fetchCount(db)
            }

            let listing: ChapterRevalidation
            if source.capabilities.contains(.revalidation),
                let revalidating = source as? any RevalidatingSource
            {
                listing = try await revalidating.chapters(seriesSlug: seriesSlug, stored: stored)
            } else {
                listing = .changed(try await source.chapters(seriesSlug: seriesSlug))
            }
            let fetched = Date.now

            let added = try await database.writer.write { db -> (new: Int, found: Int) in
                var inserted = (new: 0, found: 0)
                if case .changed(let entries) = listing, !entries.isEmpty {
                    inserted = try Self.upsert(entries, for: originId, in: db)
                }

                _ =
                    try OriginRecord
                    .filter(key: originId.rawValue)
                    .updateAll(
                        db,
                        OriginRecord.Columns.chaptersFetchedDate.set(to: fetched),
                        OriginRecord.Columns.fetchAttemptedDate.set(to: fetched),
                        OriginRecord.Columns.fetchError.set(to: nil)
                    )

                if let origin = try OriginRecord.fetchOne(db, key: originId.rawValue) {
                    try SeriesLanguagePriorityRecord.seedDefaults(for: origin.seriesId, in: db)

                    if inserted.new + inserted.found > 0 {
                        try Self.touchUpdatedDate(seriesId: origin.seriesId, in: db)

                        try CollectionRules.reconcile(series: origin.seriesId, in: db)
                    }
                }

                return inserted
            }

            log.log(
                "origin \(originId.rawValue) \(listing.summary), \(added.new) new, \(added.found) found, had \(stored)",
                level: .debug,
                category: .refresh
            )

            return added.new + added.found > 0
                ? .added(new: added.new, found: added.found) : .unchanged
        } catch is CancellationError {
            return .cancelled
        } catch NetworkError.cancelled {
            return .cancelled
        } catch {
            guard !Failure.isCancellation(error) else { return .cancelled }
            let failure = Failure(error, fallback: "Couldn't Load Chapters")
            let reason = failure.message.isEmpty ? failure.title : failure.message

            if error is DatabaseError {
                failures.record(
                    "origin \(originId.rawValue) refresh write failed - \(error)",
                    category: .refresh, log: log)
            }
            do {
                try await database.writer.write { db in
                    _ =
                        try OriginRecord
                        .filter(key: originId.rawValue)
                        .updateAll(
                            db,
                            OriginRecord.Columns.fetchAttemptedDate.set(to: Date.now),
                            OriginRecord.Columns.fetchError.set(to: reason))
                }
            } catch {
                failures.record(
                    "origin \(originId.rawValue) failure state write failed - \(error)",
                    category: .refresh, log: log)
            }
            return .failed(reason)
        }
    }
}

// MARK: - Writes

extension OriginRefresher {
    nonisolated static func write(
        _ detail: SeriesDetail,
        for originId: OriginRecord.ID,
        source: String,
        in db: Database
    ) throws -> Bool {
        guard let origin = try OriginRecord.fetchOne(db, key: originId.rawValue) else {
            return false
        }

        var metadata = try MetadataRecord.adopt(
            seriesId: origin.seriesId,
            supplier: MetadataRecord.supplier(source: source, origin: origin.slug),
            originId: originId,
            in: db
        )

        let changed = try metadata.updateChanges(db) {
            $0.synopsis = detail.synopsis
            $0.classification = detail.classification
            $0.publication = detail.publication
            $0.fetchedDate = .now
        }

        guard let metadataId = metadata.id else { return changed }

        for value in [detail.title] + detail.altTitles {
            _ = try TitleRecord.findOrCreate(
                TitleRecord(
                    id: nil, seriesId: origin.seriesId, metadataId: metadataId, value: value),
                in: db
            )
        }

        for url in detail.covers {
            _ = try CoverRecord.findOrCreate(
                CoverRecord(
                    id: nil, seriesId: origin.seriesId, metadataId: metadataId, url: url, path: nil),
                in: db
            )
        }

        for name in detail.authors {
            try AuthorRecord.attach(name, to: origin.seriesId, in: db)
        }

        for name in detail.tags {
            try TagRecord.attach(name, to: origin.seriesId, in: db)
        }

        return changed
    }

    @discardableResult
    nonisolated fileprivate static func upsert(
        _ entries: [ChapterEntry],
        for originId: OriginRecord.ID,
        in db: Database
    ) throws -> (new: Int, found: Int) {
        guard !entries.isEmpty else { return (0, 0) }
        var new: Set<Double> = []
        var found = 0

        var scanlators: [String: ScanlatorRecord.ID] = [:]
        for entry in entries where scanlators[entry.scanlator] == nil {
            let scanlator = try ScanlatorRecord.findOrCreate(
                ScanlatorRecord(id: nil, name: entry.scanlator),
                in: db
            )
            guard let scanlatorId = scanlator.id else { continue }
            scanlators[entry.scanlator] = scanlatorId

            var priority = OriginScanlatorPriorityRecord(
                originId: originId,
                scanlatorId: scanlatorId,
                priority: scanlators.count - 1
            )
            try priority.insert(db, onConflict: .ignore)
        }

        let existing =
            try ChapterRecord
            .filter(ChapterRecord.Columns.originId == originId)
            .fetchAll(db)
        let bySlug = Dictionary(
            existing.map { ($0.slug, $0) }, uniquingKeysWith: { first, _ in first })

        let inherited = try Self.readState(for: originId, in: db)
        let known = existing.isEmpty ? nil : try Self.numbers(for: originId, in: db)

        for entry in entries {
            guard let scanlatorId = scanlators[entry.scanlator] else { continue }

            if var current = bySlug[entry.slug] {
                _ = try current.updateChanges(db) {
                    $0.title = entry.title
                    $0.number = entry.number
                    $0.publishedDate = entry.publishedDate
                    $0.language = entry.language
                    $0.url = entry.url
                }
            } else {
                let sibling = inherited[entry.number]
                var chapter = ChapterRecord(
                    id: nil,
                    originId: originId,
                    scanlatorId: scanlatorId,
                    slug: entry.slug,
                    title: entry.title,
                    number: entry.number,
                    publishedDate: entry.publishedDate,
                    language: entry.language,
                    progress: sibling?.progress ?? 0,
                    lastReadDate: sibling?.lastReadDate,
                    url: entry.url,
                    path: nil
                )
                try chapter.insert(db)
                if let known, !known.contains(entry.number), new.insert(entry.number).inserted {
                    continue
                }
                found += 1
            }
        }

        return (new.count, found)
    }

    nonisolated fileprivate static func numbers(
        for originId: OriginRecord.ID,
        in db: Database
    ) throws -> Set<Double> {
        let sql = """
            SELECT DISTINCT c.\(ChapterRecord.Columns.number.name)
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(OriginRecord.databaseTableName) o
                ON o.\(OriginRecord.Columns.id.name) = c.\(ChapterRecord.Columns.originId.name)
            WHERE o.\(OriginRecord.Columns.seriesId.name) = (
                      SELECT \(OriginRecord.Columns.seriesId.name)
                      FROM \(OriginRecord.databaseTableName)
                      WHERE \(OriginRecord.Columns.id.name) = ?
                  )
            """
        return Set(try Double.fetchAll(db, sql: sql, arguments: [originId.rawValue]))
    }

    nonisolated fileprivate static func readState(
        for originId: OriginRecord.ID,
        in db: Database
    ) throws -> [Double: (progress: Double, lastReadDate: Date?)] {
        struct Row: Decodable, FetchableRecord {
            let number: Double
            let progress: Double
            let lastReadDate: Date?
        }

        let sql = """
            SELECT c.\(ChapterRecord.Columns.number.name) AS number,
                   c.\(ChapterRecord.Columns.progress.name) AS progress,
                   c.\(ChapterRecord.Columns.lastReadDate.name) AS lastReadDate
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(OriginRecord.databaseTableName) o
                ON o.\(OriginRecord.Columns.id.name) = c.\(ChapterRecord.Columns.originId.name)
            WHERE o.\(OriginRecord.Columns.seriesId.name) = (
                      SELECT \(OriginRecord.Columns.seriesId.name)
                      FROM \(OriginRecord.databaseTableName)
                      WHERE \(OriginRecord.Columns.id.name) = ?
                  )
              AND c.\(ChapterRecord.Columns.progress.name) > 0
            ORDER BY c.\(ChapterRecord.Columns.progress.name) ASC
            """

        return try Row.fetchAll(db, sql: sql, arguments: [originId.rawValue])
            .reduce(into: [Double: (progress: Double, lastReadDate: Date?)]()) {
                $0[$1.number] = (progress: $1.progress, lastReadDate: $1.lastReadDate)
            }
    }

    @discardableResult
    nonisolated fileprivate static func touchUpdatedDate(
        seriesId: SeriesRecord.ID,
        in db: Database
    ) throws -> Bool {
        let latest = try Date.fetchOne(
            db,
            sql: """
                SELECT MAX(c.\(ChapterRecord.Columns.publishedDate.name))
                FROM \(ChapterRecord.databaseTableName) c
                JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
                WHERE o.\(OriginRecord.Columns.seriesId.name) = ?
                """,
            arguments: [seriesId.rawValue]
        )
        guard let latest else { return false }

        guard var series = try SeriesRecord.fetchOne(db, key: seriesId.rawValue) else {
            return false
        }
        return try series.updateChanges(db) {
            $0.updatedDate = latest
        }
    }
}
