//
//  Compositor+Downloads.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation
import GRDB
import Network
import Observation
import Tagged

@MainActor
@Observable
final class Download: Identifiable {
    let id: ChapterRecord.ID
    let title: String
    let series: String

    private(set) var state: State = .queued
    private(set) var pagesDone = 0
    private(set) var pagesTotal = 0

    enum State: Equatable {
        case queued
        case preparing
        case downloading
        case failed(String)
    }

    init(id: ChapterRecord.ID, title: String, series: String) {
        self.id = id
        self.title = title
        self.series = series
    }

    var fraction: Double {
        guard pagesTotal > 0 else { return 0 }
        return min(1, Double(pagesDone) / Double(pagesTotal))
    }

    var isFailed: Bool {
        if case .failed = state { return true }
        return false
    }

    func advance(_ done: Int, of total: Int) {
        if state != .downloading { state = .downloading }
        guard done != pagesDone || total != pagesTotal else { return }
        pagesDone = done
        pagesTotal = total
    }

    func prepare() {
        guard state != .preparing else { return }
        state = .preparing
        pagesDone = 0
        pagesTotal = 0
    }

    func fail(_ reason: String) {
        guard state != .failed(reason) else { return }
        state = .failed(reason)
    }

    func requeue() {
        guard state != .queued else { return }
        state = .queued
        pagesDone = 0
        pagesTotal = 0
    }
}

extension Compositor {
    @MainActor
    @Observable
    final class Downloads {
        private let database: DatabaseClient
        private let registry: Registry
        private let worker: ChapterDownloader
        private let log: AppLog
        private nonisolated(unsafe) let defaults: UserDefaults

        private(set) var order: [Download] = []
        private(set) var index: [ChapterRecord.ID: Download] = [:]

        private(set) var completed = 0
        private(set) var failures = 0
        private(set) var total = 0

        private(set) var metered = false
        private(set) var waiting = false
        var asking = false

        @ObservationIgnored private(set) var run: Task<Void, Never>?
        @ObservationIgnored private var pending: [Work] = []
        @ObservationIgnored private var inFlight: [String: Int] = [:]
        @ObservationIgnored private var slots: [Int64: Work] = [:]
        @ObservationIgnored private var parked: Set<ChapterRecord.ID> = []
        @ObservationIgnored private var answer: Bool?
        @ObservationIgnored private var monitor: NWPathMonitor?
        @ObservationIgnored private var drift: [Int64: Int64] = [:]
        @ObservationIgnored private var halted = false
        @ObservationIgnored private var failureLog = AppLog.Failures()

        @ObservationIgnored private lazy var task = ContinuedTask(
            identifier: Constants.Tasks.downloads,
            log: log,
            tick: { [weak self] in
                guard let self, self.isRunning, self.total > 0 else { return nil }
                return ContinuedTask.Tick(
                    done: self.units,
                    total: Int64(self.total) * Limits.scale,
                    subtitle: "\(self.completed) of \(self.total)"
                )
            },
            drift: { [weak self] in
                guard let self else { return }
                for (id, current) in self.drift {
                    self.drift[id] = current + (Limits.ceiling - current) / 4
                }
            }
        )

        var isRunning: Bool { run != nil }

        #if DEBUG
            func seedDemo(
                _ chapters: [(id: ChapterRecord.ID, title: String, series: String)],
                completed done: Int,
                waiting stalled: Bool
            ) {
                guard order.isEmpty else { return }

                let items = chapters.map { Download(id: $0.id, title: $0.title, series: $0.series) }
                order = items
                for item in items { index[item.id] = item }
                total = items.count + done
                completed = done
                waiting = stalled

                guard !stalled, items.count > 2 else { return }
                items[0].advance(3, of: 10)
                items[1].advance(5, of: 12)
                items[2].fail("The source returned an error")
                failures = 1
            }
        #endif

        private enum Limits {
            static let width = 3

            static let scale: Int64 = 1000
            static let ceiling: Int64 = 900
        }

        nonisolated init(
            database: DatabaseClient,
            registry: Registry,
            store: any AssetStoring,
            log: AppLog = .shared,
            root: URL = ChapterRecord.storage,
            defaults: UserDefaults = .standard
        ) {
            self.database = database
            self.registry = registry
            self.worker = ChapterDownloader(database: database, store: store, log: log, root: root)
            self.log = log
            self.defaults = defaults
        }

        // MARK: Enqueue

        @discardableResult
        func enqueue(chapter id: ChapterRecord.ID) -> Task<Void, Never>? {
            enqueue(chapters: [id])
        }

        @discardableResult
        func enqueue(chapters ids: [ChapterRecord.ID]) -> Task<Void, Never>? {
            let wanted = ids.filter { index[$0] == nil || index[$0]?.isFailed == true }
            guard !wanted.isEmpty else { return nil }

            return Task { [weak self] in
                guard let self else { return }
                let work = await self.resolve(wanted)
                self.admit(work)
            }
        }

        @discardableResult
        func enqueue(unreadFor series: SeriesRecord.ID) -> Task<Void, Never> {
            Task { [weak self] in
                guard let self else { return }
                let ids = await self.unread(for: series)
                guard !ids.isEmpty else { return }
                self.admit(await self.resolve(ids))
            }
        }

        @discardableResult
        func enqueue(next count: Int, for series: SeriesRecord.ID) -> Task<Void, Never> {
            Task { [weak self] in
                guard let self else { return }
                let ids = Array(await self.unread(for: series).prefix(count))
                guard !ids.isEmpty else { return }
                self.admit(await self.resolve(ids))
            }
        }

        @discardableResult
        func enqueue(allFor series: SeriesRecord.ID) -> Task<Void, Never> {
            Task { [weak self] in
                guard let self else { return }
                let ids = await self.all(for: series)
                guard !ids.isEmpty else { return }
                self.admit(await self.resolve(ids))
            }
        }

        private func admit(_ work: [Work]) {
            let fresh = work.filter { index[$0.id] == nil }
            let retried = work.filter { index[$0.id]?.isFailed == true }
            guard !fresh.isEmpty || !retried.isEmpty else { return }

            let items = fresh.map { Download(id: $0.id, title: $0.title, series: $0.series) }
            order.append(contentsOf: items)
            for item in items { index[item.id] = item }
            total += fresh.count

            for item in retried {
                index[item.id]?.requeue()
                failures = max(0, failures - 1)
            }

            pending.append(contentsOf: fresh + retried)
            persist()
            drain()
        }

        // MARK: Cancel and delete

        func cancel(chapter id: ChapterRecord.ID) {
            pending.removeAll { $0.id == id }
            parked.remove(id)
            discard(id)
            if pending.isEmpty, slots.isEmpty { waiting = false }
            persist()
            Task { [worker] in await worker.cancel(id) }
        }

        func cancelAll() {
            guard !order.isEmpty else { return }
            log.log("queue cancelled at \(completed) of \(total)", category: .downloads)

            pending = []
            order = []
            index = [:]
            slots = [:]
            parked = []
            inFlight = [:]
            drift = [:]
            total = 0
            completed = 0
            failures = 0
            waiting = false
            asking = false
            persist()

            run?.cancel()
            Task { [worker] in await worker.cancelAll() }
        }

        @discardableResult
        func delete(chapter id: ChapterRecord.ID) -> Task<Void, Never>? {
            delete(chapters: [id])
        }

        @discardableResult
        func delete(chapters ids: [ChapterRecord.ID]) -> Task<Void, Never>? {
            guard !ids.isEmpty else { return nil }
            return Task { [weak self] in
                guard let self else { return }
                await self.worker.forget(ids)
                await self.sweep().value
            }
        }

        @discardableResult
        func delete(for series: SeriesRecord.ID) -> Task<Void, Never> {
            Task { [weak self] in
                guard let self else { return }
                let ids = await self.downloaded(for: series)
                guard !ids.isEmpty else { return }
                await self.worker.forget(ids)
                await self.sweep().value
            }
        }

        @discardableResult
        func deleteAfterReading(series: SeriesRecord.ID, finished: [Double]) -> Task<Void, Never>? {
            let setting =
                defaults.string(forKey: Preferences.Key.downloadsDeleteAfterReading)
                .flatMap(DeleteAfterReading.init(rawValue:))
                ?? Preferences.Default.downloadsDeleteAfterReading
            guard let keep = setting.keep, !finished.isEmpty else { return nil }

            return Task { [weak self] in
                guard let self else { return }
                let ids: [ChapterRecord.ID] =
                    (try? await self.database.reader.read { db in
                        let targets = Self.targets(
                            finished: finished, among: try Self.numbers(for: series, in: db),
                            keep: keep)
                        return try Self.readDownloads(for: series, numbers: targets, in: db)
                    }) ?? []
                guard !ids.isEmpty else { return }
                self.log.log(
                    "deleting \(ids.count) read chapter(s) after reading", category: .downloads)
                await self.worker.forget(ids)
                await self.sweep().value
            }
        }

        nonisolated static func targets(finished: [Double], among numbers: [Double], keep: Int)
            -> Set<Double>
        {
            Set(
                finished.compactMap { number in
                    numbers.firstIndex(of: number).flatMap { $0 >= keep ? numbers[$0 - keep] : nil }
                })
        }

        // MARK: Launch

        func restore() {
            let ids =
                (defaults.array(forKey: Preferences.Key.downloadQueue) as? [Int])?
                .map { ChapterRecord.ID(rawValue: Int64($0)) } ?? []

            guard !ids.isEmpty else { return }

            log.log("restoring \(ids.count) queued chapter(s)", category: .downloads)
            enqueue(chapters: ids)
        }

        @discardableResult
        func sweep() -> Task<Void, Never> {
            let queued = order.map(\.id)
            return Task { [worker] in await worker.sweep(alsoKeeping: queued) }
        }

        func register() {
            task.register { [weak self] in self?.cancelAll() }
        }

        func watchNetwork() {
            guard monitor == nil else { return }
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                let metered = path.isExpensive || path.isConstrained
                Task { @MainActor [weak self] in self?.network(metered: metered) }
            }
            monitor.start(queue: DispatchQueue(label: "moe.aletheia.downloads.network"))
            self.monitor = monitor
        }

        func network(metered: Bool) {
            guard metered != self.metered else { return }
            self.metered = metered
            if !metered {
                answer = nil
                asking = false
            }
            reconsider()
        }

        func reconsider() {
            guard !blocked else { return park() }
            waiting = false
            if !pending.isEmpty { drain() }
        }

        func approve() {
            answer = true
            asking = false
            reconsider()
        }

        func decline() {
            answer = false
            asking = false
        }

        private var policy: MobileDataDownloads {
            defaults.string(forKey: Preferences.Key.downloadsMobileData)
                .flatMap(MobileDataDownloads.init(rawValue:))
                ?? Preferences.Default.downloadsMobileData
        }

        private var blocked: Bool {
            guard metered else { return false }
            switch policy {
            case .allow: return false
            case .ask: return answer != true
            case .wifiOnly: return true
            }
        }

        private func park() {
            waiting = !pending.isEmpty || !slots.isEmpty
            if waiting, policy == .ask, answer == nil { asking = true }
            for id in slots.keys.map(ChapterRecord.ID.init(rawValue:)) where !parked.contains(id) {
                parked.insert(id)
                Task { [worker] in await worker.cancel(id) }
            }
        }

        // MARK: The walk

        private func drain() {
            guard run == nil else { return }
            guard !blocked else { return park() }
            halted = false
            failureLog = AppLog.Failures()
            log.log("download run started - \(pending.count) queued", category: .downloads)

            run = Task { [weak self] in
                await self?.walk()
                self?.finish()
            }

            task.submit(title: "Downloading Chapters", subtitle: "\(completed) of \(total)")
        }

        private func walk() async {
            await withTaskGroup(of: ChapterDownloader.Outcome.self) { group in
                fill(&group)

                while let outcome = await group.next() {
                    settle(outcome)
                    guard !Task.isCancelled else { continue }
                    fill(&group)
                }
            }
        }

        private func fill(_ group: inout TaskGroup<ChapterDownloader.Outcome>) {
            while let work = take() {
                dispatch(work)

                let item = index[work.id]
                group.addTask { [worker] in
                    await worker.store(work) { done, total in
                        Task { @MainActor in item?.advance(done, of: total) }
                    }
                }
            }
        }

        private func take() -> Work? {
            guard !halted, !blocked else { return nil }
            guard
                let next = pending.firstIndex(where: {
                    (inFlight[$0.sourceSlug] ?? 0) < Limits.width
                })
            else { return nil }

            return pending.remove(at: next)
        }

        private func dispatch(_ work: Work) {
            inFlight[work.sourceSlug, default: 0] += 1
            slots[work.id.rawValue] = work
            drift[work.id.rawValue] = 0
            index[work.id]?.prepare()
            task.advance()
        }

        private func settle(_ outcome: ChapterDownloader.Outcome) {
            switch outcome {
            case .stored(let id, _):
                completed += 1
                parked.remove(id)
                discard(id)

            case .cancelled(let id):
                if parked.remove(id) != nil, let work = slots[id.rawValue] {
                    release(id)
                    index[id]?.requeue()
                    pending.insert(work, at: 0)
                } else {
                    discard(id)
                }

            case .failed(let id, let reason, let diagnostic):
                parked.remove(id)
                failures += 1
                release(id)
                index[id]?.fail(reason)
                failureLog.record(diagnostic, category: .downloads, log: log)

            case .noSpace(let id):
                halted = true
                failures += 1
                release(id)
                index[id]?.fail("Not enough storage left.")
                failureLog.record(
                    "queue halted - not enough storage", level: .warning,
                    category: .downloads, log: log)
            }

            persist()
            task.advance()
        }

        private func finish() {
            failureLog.finish(category: .downloads, log: log)
            if !Task.isCancelled {
                log.log(
                    "downloads done: \(completed) ok, \(failures) failed, \(pending.count) left",
                    category: .downloads)
            }
            run = nil
            inFlight = [:]
            slots = [:]
            drift = [:]

            guard pending.isEmpty || halted || blocked else { return drain() }
            if blocked { park() }

            if order.isEmpty {
                total = 0
                completed = 0
                failures = 0
            }

            task.finish()
        }

        // MARK: State helpers

        private func discard(_ id: ChapterRecord.ID) {
            release(id)
            index[id] = nil
            order.removeAll { $0.id == id }
        }

        private func release(_ id: ChapterRecord.ID) {
            drift[id.rawValue] = nil
            guard let slug = slots.removeValue(forKey: id.rawValue)?.sourceSlug else { return }
            inFlight[slug] = max(0, (inFlight[slug] ?? 1) - 1)
        }

        private var units: Int64 {
            let live = order.reduce(Int64(0)) { running, item in
                guard slots[item.id.rawValue] != nil else { return running }
                let real = Int64(item.fraction * Double(Limits.ceiling))
                return running + max(real, drift[item.id.rawValue] ?? 0)
            }

            return min(Int64(completed) * Limits.scale + live, Int64(total) * Limits.scale)
        }

        private func persist() {
            defaults.set(
                order.map { Int($0.id.rawValue) },
                forKey: Preferences.Key.downloadQueue
            )
        }

    }
}

// MARK: - The work list

extension Compositor.Downloads {
    struct Work: Sendable {
        let id: ChapterRecord.ID
        let originId: OriginRecord.ID
        let slug: String
        let originSlug: String
        let sourceSlug: String
        let source: Source
        let title: String
        let series: String
    }

    private struct Row: Decodable, FetchableRecord {
        let id: Int64
        let originId: Int64
        let slug: String
        let title: String
        let originSlug: String
        let sourceSlug: String
        let series: String
    }

    private func resolve(_ ids: [ChapterRecord.ID]) async -> [Work] {
        let rows =
            (try? await database.reader.read { db in
                try Self.rows(for: ids, in: db)
            }) ?? []

        let byId = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })

        return ids.compactMap { id -> Work? in
            guard let row = byId[id.rawValue],
                let source = registry.source(slug: row.sourceSlug)
            else { return nil }

            return Work(
                id: ChapterRecord.ID(rawValue: row.id),
                originId: OriginRecord.ID(rawValue: row.originId),
                slug: row.slug,
                originSlug: row.originSlug,
                sourceSlug: row.sourceSlug,
                source: source,
                title: row.title,
                series: row.series
            )
        }
    }

    private func unread(for series: SeriesRecord.ID) async -> [ChapterRecord.ID] {
        (try? await database.reader.read { db in
            try Self.unread(for: series, in: db)
        }) ?? []
    }

    private func all(for series: SeriesRecord.ID) async -> [ChapterRecord.ID] {
        (try? await database.reader.read { db in
            try Self.all(for: series, in: db)
        }) ?? []
    }

    private func downloaded(for series: SeriesRecord.ID) async -> [ChapterRecord.ID] {
        (try? await database.reader.read { db in
            try Self.downloaded(for: series, in: db)
        }) ?? []
    }

    nonisolated private static func rows(for ids: [ChapterRecord.ID], in db: Database) throws
        -> [Row]
    {
        let list = ids.map { String($0.rawValue) }.joined(separator: ",")
        guard !list.isEmpty else { return [] }

        let sql = """
            SELECT
                c.id AS id,
                c.\(ChapterRecord.Columns.originId.name) AS originId,
                c.\(ChapterRecord.Columns.slug.name) AS slug,
                c.\(ChapterRecord.Columns.title.name) AS title,
                o.\(OriginRecord.Columns.slug.name) AS originSlug,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug,
                e.\(EntryView.Columns.title.name) AS series
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
            JOIN \(SourceRecord.databaseTableName) src
              ON src.id = o.\(OriginRecord.Columns.sourceId.name)
             AND src.\(SourceRecord.Columns.installed.name) = 1
             AND src.\(SourceRecord.Columns.disabled.name) = 0
            JOIN \(EntryView.databaseTableName) e
              ON e.\(EntryView.Columns.seriesId.name) = o.\(OriginRecord.Columns.seriesId.name)
            WHERE c.id IN (\(list))
              AND c.\(ChapterRecord.Columns.path.name) IS NULL
            """

        return try Row.fetchAll(db, sql: sql)
    }

    nonisolated private static func unread(for series: SeriesRecord.ID, in db: Database) throws
        -> [ChapterRecord.ID]
    {
        let sql = """
            SELECT b.chapterId AS id
            FROM \(BestChapterView.databaseTableName) b
            JOIN \(ChapterRecord.databaseTableName) c ON c.id = b.chapterId
            WHERE b.seriesId = ?
              AND b.rank = 1
              AND b.isVisible = 1
              AND b.progress < 1
              AND c.\(ChapterRecord.Columns.path.name) IS NULL
            ORDER BY b.number ASC
            """

        return try Int64.fetchAll(db, sql: sql, arguments: [series.rawValue])
            .map { ChapterRecord.ID(rawValue: $0) }
    }

    nonisolated private static func all(for series: SeriesRecord.ID, in db: Database) throws
        -> [ChapterRecord.ID]
    {
        let sql = """
            SELECT b.chapterId AS id
            FROM \(BestChapterView.databaseTableName) b
            JOIN \(ChapterRecord.databaseTableName) c ON c.id = b.chapterId
            WHERE b.seriesId = ?
              AND b.rank = 1
              AND b.isVisible = 1
              AND c.\(ChapterRecord.Columns.path.name) IS NULL
            ORDER BY b.number ASC
            """

        return try Int64.fetchAll(db, sql: sql, arguments: [series.rawValue])
            .map { ChapterRecord.ID(rawValue: $0) }
    }

    nonisolated private static func numbers(for series: SeriesRecord.ID, in db: Database) throws
        -> [Double]
    {
        let sql = """
            SELECT DISTINCT b.number
            FROM \(BestChapterView.databaseTableName) b
            WHERE b.seriesId = ?
              AND b.rank = 1
              AND b.isVisible = 1
            ORDER BY b.number ASC
            """

        return try Double.fetchAll(db, sql: sql, arguments: [series.rawValue])
    }

    nonisolated private static func readDownloads(
        for series: SeriesRecord.ID, numbers: Set<Double>, in db: Database
    ) throws -> [ChapterRecord.ID] {
        guard !numbers.isEmpty else { return [] }

        let sql = """
            SELECT c.id AS id
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
            WHERE o.\(OriginRecord.Columns.seriesId.name) = ?
              AND c.\(ChapterRecord.Columns.path.name) IS NOT NULL
              AND c.\(ChapterRecord.Columns.progress.name) >= 1
              AND c.\(ChapterRecord.Columns.number.name) IN (\(databaseQuestionMarks(count: numbers.count)))
            """

        var arguments: StatementArguments = [series.rawValue]
        arguments += StatementArguments(Array(numbers))
        return try Int64.fetchAll(db, sql: sql, arguments: arguments)
            .map { ChapterRecord.ID(rawValue: $0) }
    }

    nonisolated private static func downloaded(for series: SeriesRecord.ID, in db: Database) throws
        -> [ChapterRecord.ID]
    {
        let sql = """
            SELECT c.id AS id
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
            WHERE o.\(OriginRecord.Columns.seriesId.name) = ?
              AND c.\(ChapterRecord.Columns.path.name) IS NOT NULL
            """

        return try Int64.fetchAll(db, sql: sql, arguments: [series.rawValue])
            .map { ChapterRecord.ID(rawValue: $0) }
    }
}

// MARK: - The worker

actor ChapterDownloader {
    private let database: DatabaseClient
    private let store: any AssetStoring
    private let log: AppLog
    private let root: URL

    private var running: [Int64: Task<Outcome, Never>] = [:]

    init(database: DatabaseClient, store: any AssetStoring, log: AppLog, root: URL) {
        self.database = database
        self.store = store
        self.log = log
        self.root = root
    }

    enum Outcome: Sendable {
        case stored(id: ChapterRecord.ID, pages: Int)
        case failed(id: ChapterRecord.ID, reason: String, diagnostic: AppLog.Message)
        case cancelled(id: ChapterRecord.ID)
        case noSpace(id: ChapterRecord.ID)
    }

    private enum Limits {
        static let freeSpace: Int64 = 200 * 1024 * 1024
    }

    func store(
        _ work: Compositor.Downloads.Work,
        onProgress: @escaping @Sendable (Int, Int) -> Void
    ) async -> Outcome {
        if let existing = running[work.id.rawValue] { return await existing.value }

        let task = Task { [store, database, root] in
            await Self.perform(
                work, store: store, database: database, root: root, onProgress: onProgress)
        }

        running[work.id.rawValue] = task
        defer { running[work.id.rawValue] = nil }

        return await task.value
    }

    func cancel(_ id: ChapterRecord.ID) {
        running[id.rawValue]?.cancel()
    }

    func cancelAll() {
        for task in running.values {
            task.cancel()
        }
    }

    func forget(_ ids: [ChapterRecord.ID]) async {
        do {
            try await database.writer.write { db in
                _ =
                    try ChapterRecord
                    .filter(ids.map(\.rawValue).contains(ChapterRecord.Columns.id))
                    .updateAll(db, ChapterRecord.Columns.path.set(to: nil as String?))
            }
            log.log("cleared \(ids.count) download path(s)", category: .downloads)
        } catch {
            log.log(
                "could not clear \(ids.count) download path(s) - \(error)", level: .error,
                category: .downloads)
        }
    }

    func sweep(alsoKeeping queued: [ChapterRecord.ID]) async {
        do {
            let live = try await database.reader.read { db in
                try ChapterRecord.stored(in: db)
            }

            let working = try await database.reader.read { db in
                try Self.locations(for: queued, in: db, root: root)
            }

            let removed = try store.sweep(root, keeping: live.union(working))
            log.log("swept \(removed) orphaned chapter file(s)", category: .downloads)

            let missing = live.filter { store.resolve($0) == nil }
            if !missing.isEmpty {
                try await database.writer.write { db in
                    try ChapterRecord.forget(Array(missing), in: db)
                }
                log.log(
                    "cleared \(missing.count) chapter path(s) with no files", level: .warning,
                    category: .downloads)
            }
        } catch {
            log.log("chapter sweep aborted - \(error)", category: .downloads)
        }
    }
}

// MARK: - Performing one chapter

extension ChapterDownloader {
    nonisolated private static func perform(
        _ work: Compositor.Downloads.Work,
        store: any AssetStoring,
        database: DatabaseClient,
        root: URL,
        onProgress: @escaping @Sendable (Int, Int) -> Void
    ) async -> Outcome {
        do {
            guard hasSpace(at: root) else { return .noSpace(id: work.id) }

            let pages = try await work.source.content(
                seriesSlug: work.originSlug,
                chapterSlug: work.slug
            )
            guard !pages.isEmpty else {
                return .failed(
                    id: work.id, reason: "This chapter has no pages.",
                    diagnostic: "chapter \(work.id.rawValue) unavailable - \(SourceError.noPages)")
            }

            onProgress(0, pages.count)

            let asset = Asset(
                key: "\(work.originId.rawValue)/\(work.slug)",
                parts: pages.sorted { $0.index < $1.index }.map(\.url),
                folder: root,
                headers: work.source.requestHeaders
            )

            let path = try await store.store(asset) { done, total in
                onProgress(done, total)
            }

            try await database.writer.write { db in
                _ =
                    try ChapterRecord
                    .filter(key: work.id.rawValue)
                    .updateAll(db, ChapterRecord.Columns.path.set(to: path))
            }

            return .stored(id: work.id, pages: pages.count)
        } catch is CancellationError {
            return .cancelled(id: work.id)
        } catch NetworkError.cancelled {
            return .cancelled(id: work.id)
        } catch {
            if Failure.isCancellation(error) { return .cancelled(id: work.id) }
            if (error as? CocoaError)?.code == .fileWriteOutOfSpace { return .noSpace(id: work.id) }
            return .failed(
                id: work.id, reason: reason(for: error),
                diagnostic: "chapter \(work.id.rawValue) download failed - \(error)")
        }
    }

    nonisolated private static func hasSpace(at root: URL) -> Bool {
        let values = try? root.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]
        )

        guard let available = values?.volumeAvailableCapacityForImportantUsage else { return true }
        return available > Limits.freeSpace
    }

    nonisolated private static func reason(for error: Error) -> String {
        Failure(error, fallback: "Couldn't download").sentence
    }

    nonisolated private static func locations(
        for ids: [ChapterRecord.ID],
        in db: Database,
        root: URL
    ) throws -> Set<String> {
        guard !ids.isEmpty else { return [] }

        let sql = """
            SELECT
                c.\(ChapterRecord.Columns.originId.name) AS originId,
                c.\(ChapterRecord.Columns.slug.name) AS slug
            FROM \(ChapterRecord.databaseTableName) c
            WHERE c.id IN (\(ids.map { String($0.rawValue) }.joined(separator: ",")))
            """

        let rows = try Row.fetchAll(db, sql: sql)

        return Set(
            rows.map { row in
                let asset = Asset(
                    key: "\(row.originId)/\(row.slug)",
                    parts: [URL(filePath: "/"), URL(filePath: "/")],
                    folder: root,
                    headers: [:]
                )
                return Constants.Paths.relative(asset.location)
            })
    }

    private struct Row: Decodable, FetchableRecord {
        let originId: Int64
        let slug: String
    }
}
