//
//  Compositor+Trackers.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation
import GRDB
import Tagged
import Observation

extension Compositor {
    @MainActor
    @Observable
    final class Trackers {
        private let database: DatabaseClient
        private let authority: TrackerAuthority
        private let worker: TrackerSyncer
        private let log: AppLog

        private(set) var accounts: [Tracker: TrackerCredential] = [:]
        private(set) var pending = 0
        private(set) var failing = 0
        private(set) var active: Set<Sync> = []

        struct Sync: Hashable, Sendable {
            let series: Int64
            let tracker: Tracker
        }
        private(set) var deadAccounts: Set<Tracker> = []

        var needingSignIn: Set<Tracker> {
            let stranded = accounts.filter { $0.value.needsReauthentication }.keys
            return Set(stranded).union(deadAccounts.filter { accounts[$0] != nil })
        }

        @ObservationIgnored private var drains: [Tracker: Task<Void, Never>] = [:]
        @ObservationIgnored private var watch: Task<Void, Never>?

        var isConnected: Bool { !accounts.isEmpty }

        nonisolated init(
            database: DatabaseClient,
            authority: TrackerAuthority,
            services: [Tracker: any TrackerService],
            log: AppLog = .shared
        ) {
            self.database = database
            self.authority = authority
            self.worker = TrackerSyncer(database: database, authority: authority, services: services, log: log)
            self.log = log
        }

        // MARK: Accounts

        func hydrate() {
            accounts = authority.accounts()
        }

        func authorization(for tracker: Tracker) throws -> TrackerAuthority.Authorization {
            try authority.authorization(for: tracker)
        }

        func complete(_ callback: URL, with authorization: TrackerAuthority.Authorization) async throws {
            let credential = try await authority.complete(callback, with: authorization)
            accounts[authorization.tracker] = credential
            deadAccounts.remove(authorization.tracker)
            schedule()
        }

        func signOut(_ tracker: Tracker) async {
            await authority.signOut(tracker)
            accounts[tracker] = nil
            deadAccounts.remove(tracker)
        }

        // MARK: Draining

        func restore() {
            guard watch == nil else { return }

            watch = Task { [weak self, database] in
                let observation = ValueObservation.tracking { db in
                    try SeriesTrackerRecord
                        .filter(SeriesTrackerRecord.Columns.pendingProgress != nil
                                || SeriesTrackerRecord.Columns.pendingStatus != nil)
                        .fetchCount(db)
                }

                do {
                    for try await count in observation.values(in: database.reader) {
                        guard let self else { return }
                        self.log.log("queue observation fired - \(count) dirty", category: "trackers.timing")
                        if count != self.pending { self.pending = count }
                        if count > 0 { self.schedule() }
                    }
                } catch {
                    self?.log.log("tracker queue observation FAILED - \(error)", category: "trackers")
                }
            }

            refreshCounts()
        }

        func schedule() {
            guard isConnected else { return }
            for tracker in accounts.keys { start(tracker) }
        }

        func flush() {
            schedule()
        }

        private func start(_ tracker: Tracker) {
            guard drains[tracker] == nil else {
                log.log("[\(tracker.rawValue)] lane already running - not started", category: "trackers.timing")
                return
            }

            log.log("[\(tracker.rawValue)] lane starting", category: "trackers.timing")

            drains[tracker] = Task { [weak self] in
                await self?.run(tracker)
                self?.drains[tracker] = nil
            }
        }

        private func run(_ tracker: Tracker) async {
            let laneBegan = Date.now
            defer {
                log.log("[\(tracker.rawValue)] lane finished in \(Timing.ms(laneBegan))", category: "trackers.timing")
                refreshCounts()
            }

            var processed: Set<Int64> = []
            var lastPush: Date?

            while !Task.isCancelled {
                let pending: [SeriesTrackerRecord]
                let readBegan = Date.now
                do {
                    pending = try await database.reader.read {
                        try SeriesTrackerRecord.dirty(for: tracker, in: $0)
                    }
                    log.log(
                        "[\(tracker.rawValue)] queue read in \(Timing.ms(readBegan)) - \(pending.count) row(s)",
                        category: "trackers.timing"
                    )
                } catch {
                    log.log("[\(tracker.rawValue)] drain FAILED to read queue - \(error)", category: "trackers")
                    return
                }

                let links = pending.filter { $0.id.map { !processed.contains($0.rawValue) } ?? false }
                guard !links.isEmpty else { return }

                guard let credential = accounts[tracker] else { return }

                guard !credential.needsReauthentication else {
                    if deadAccounts.insert(tracker).inserted {
                        log.log("[\(tracker.rawValue)] needs reauthentication - lane halted", category: "trackers")
                    }
                    return
                }

                log.log("[\(tracker.rawValue)] draining \(links.count) push(es)", category: "trackers")

                for link in links {
                    guard let id = link.id?.rawValue else { continue }
                    processed.insert(id)

                    let mark = Sync(series: link.seriesId.rawValue, tracker: tracker)
                    active.insert(mark)
                    defer { active.remove(mark) }

                    if let lastPush {
                        let paceBegan = Date.now
                        await pace(tracker, since: lastPush)
                        log.log("[\(tracker.rawValue)] paced \(Timing.ms(paceBegan))", category: "trackers.timing")
                    }

                    let pushBegan = Date.now
                    log.log(
                        "[\(tracker.rawValue)] push \(link.remoteTitle) - queued \(link.pendingProgress.map(String.init) ?? "-")/\(link.pendingStatus?.rawValue ?? "-")",
                        category: "trackers.timing"
                    )

                    do {
                        try await worker.push(link)
                        lastPush = .now
                        log.log(
                            "[\(tracker.rawValue)] push \(link.remoteTitle) done in \(Timing.ms(pushBegan))",
                            category: "trackers.timing"
                        )
                    } catch let error as TrackerError where error.isTerminal {
                        log.log("[\(tracker.rawValue)] lane halted - \(error.localizedDescription)", category: "trackers")
                        deadAccounts.insert(tracker)
                        hydrate()
                        return
                    } catch {
                        lastPush = .now
                        log.log(
                            "[\(tracker.rawValue)] push \(link.remoteTitle) FAILED after \(Timing.ms(pushBegan)) - \(error)",
                            category: "trackers.timing"
                        )
                        continue
                    }
                }
            }
        }

        private func pace(_ tracker: Tracker, since last: Date) async {
            let spacing: Duration = switch tracker {
            case .anilist: .milliseconds(60_000 / Constants.Trackers.anilistRequestsPerMinute)
            case .myAnimeList: Constants.Trackers.malRequestSpacing
            }

            let elapsed = Duration.seconds(Date.now.timeIntervalSince(last))
            guard elapsed < spacing else { return }

            try? await Task.sleep(for: spacing - elapsed)
        }

        func refreshCounts() {
            Task { [weak self, database] in
                let counts = try? await database.reader.read { db in
                    (
                        pending: try SeriesTrackerRecord
                            .filter(SeriesTrackerRecord.Columns.pendingProgress != nil
                                    || SeriesTrackerRecord.Columns.pendingStatus != nil)
                            .fetchCount(db),
                        failing: try SeriesTrackerRecord
                            .filter(SeriesTrackerRecord.Columns.syncError != nil)
                            .fetchCount(db)
                    )
                }
                guard let self, let counts else { return }
                if counts.pending != self.pending { self.pending = counts.pending }
                if counts.failing != self.failing { self.failing = counts.failing }
            }
        }

        // MARK: One series

        func search(_ tracker: Tracker, query: String, adult: Bool) async throws -> [TrackerCandidate] {
            try await worker.search(tracker, query: query, adult: adult)
        }

        func entry(_ tracker: Tracker, remoteId: Int64) async throws -> TrackerEntry {
            try await worker.remote(tracker, remoteId: remoteId)
        }

        func link(
            series: SeriesRecord.ID,
            tracker: Tracker,
            candidate: TrackerCandidate,
            status: Status,
            update: TrackerUpdate? = nil
        ) async throws {
            let mark = Sync(series: series.rawValue, tracker: tracker)
            active.insert(mark)
            defer { active.remove(mark) }

            do {
                try await worker.link(
                    series: series,
                    tracker: tracker,
                    candidate: candidate,
                    status: status,
                    update: update
                )
            } catch {
                strand(tracker, on: error)
                throw error
            }
            refreshCounts()
        }

        func unlink(_ link: SeriesTrackerRecord, removeRemote: Bool = false) async throws {
            try await worker.unlink(link, removeRemote: removeRemote)
            refreshCounts()
        }

        func edit(_ link: SeriesTrackerRecord, update: TrackerUpdate) async throws {
            let mark = Sync(series: link.seriesId.rawValue, tracker: link.tracker)
            active.insert(mark)
            defer { active.remove(mark) }

            do {
                try await worker.edit(link, update: update)
            } catch {
                strand(link.tracker, on: error)
                throw error
            }
            refreshCounts()
        }

        private func strand(_ tracker: Tracker, on error: Error) {
            guard (error as? TrackerError)?.isTerminal == true else { return }
            deadAccounts.insert(tracker)
            hydrate()
        }

        func retry(_ link: SeriesTrackerRecord) {
            deadAccounts.remove(link.tracker)
            flush()
        }

        func isSyncing(series: Int64) -> Bool {
            active.contains { $0.series == series }
        }

        func syncing(series: Int64) -> Set<Tracker> {
            Set(active.filter { $0.series == series }.map(\.tracker))
        }
    }
}

// MARK: - Worker

actor TrackerSyncer {
    private let database: DatabaseClient
    private let authority: TrackerAuthority
    private let services: [Tracker: any TrackerService]
    private let log: AppLog

    init(
        database: DatabaseClient,
        authority: TrackerAuthority,
        services: [Tracker: any TrackerService],
        log: AppLog
    ) {
        self.database = database
        self.authority = authority
        self.services = services
        self.log = log
    }

    func search(_ tracker: Tracker, query: String, adult: Bool) async throws -> [TrackerCandidate] {
        let service = try service(for: tracker)
        return try await attempt(tracker) { try await service.search(query, adult: adult, token: $0) }
    }

    func remote(_ tracker: Tracker, remoteId: Int64) async throws -> TrackerEntry {
        let service = try service(for: tracker)
        return try await attempt(tracker) {
            try await service.entry(remoteId: remoteId, token: $0)
        }
    }

    // MARK: Link

    func link(
        series: SeriesRecord.ID,
        tracker: Tracker,
        candidate: TrackerCandidate,
        status: Status,
        update: TrackerUpdate? = nil
    ) async throws {
        let service = try service(for: tracker)

        let remote = try await attempt(tracker) {
            try await service.entry(remoteId: candidate.id, token: $0)
        }

        let (local, started) = try await database.reader.read { db in
            (
                try SeriesTrackerRecord.watermark(for: series, in: db),
                try Self.startDate(for: series, in: db)
            )
        }

        let progress = Self.clamp(update?.progress ?? max(remote.progress, local), to: remote.totalChapters)
        let seeded = try await write(
            TrackerUpdate(
                remoteId: candidate.id,
                entryId: remote.entryId,
                progress: progress > remote.progress || !remote.isListed ? progress : nil,
                status: update?.status ?? (remote.isListed ? nil : status),
                score: update?.score,
                startDate: remote.isListed ? nil : started
            ),
            service: service,
            tracker: tracker,
            existing: remote
        )

        var record = SeriesTrackerRecord(
            seriesId: series,
            tracker: tracker,
            remoteId: candidate.id,
            remoteEntryId: seeded.entryId,
            remoteTitle: seeded.title.isEmpty ? candidate.title : seeded.title,
            remoteStatus: seeded.status,
            remoteProgress: seeded.progress,
            remoteScore: seeded.score,
            totalChapters: seeded.totalChapters ?? candidate.totalChapters
        )
        record.syncedDate = .now
        record.attemptedDate = .now

        let row = record
        try await database.writer.write { db in
            var inserted = row
            try inserted.insert(db, onConflict: .replace)
        }

        log.log("[\(tracker.rawValue)] linked \(record.remoteTitle) at \(record.remoteProgress)", category: "trackers")
    }

    func unlink(_ link: SeriesTrackerRecord, removeRemote: Bool) async throws {
        guard let id = link.id else { return }

        defer {
            Task { [database] in
                try? await database.writer.write { db in
                    _ = try SeriesTrackerRecord.deleteOne(db, key: id.rawValue)
                }
            }
        }

        guard removeRemote else { return }

        guard let service = services[link.tracker], let token = try? await authority.token(for: link.tracker) else {
            return
        }

        let entry = TrackerEntry(
            remoteId: link.remoteId,
            title: link.remoteTitle,
            entryId: link.remoteEntryId
        )
        try? await service.delete(entry, token: token)
    }

    // MARK: Edit

    func edit(_ link: SeriesTrackerRecord, update: TrackerUpdate) async throws {
        let service = try service(for: link.tracker)

        let existing = TrackerEntry(
            remoteId: link.remoteId,
            title: link.remoteTitle,
            totalChapters: link.totalChapters,
            entryId: link.remoteEntryId,
            status: link.remoteStatus,
            progress: link.remoteProgress,
            score: link.remoteScore
        )

        do {
            let result = try await write(update, service: service, tracker: link.tracker, existing: existing)
            try await store(result, on: link, clearingQueue: true)
        } catch {
            try await record(failure: error, on: link)
            throw error
        }
    }

    // MARK: Push

    func push(_ link: SeriesTrackerRecord) async throws {
        guard let service = services[link.tracker] else { throw TrackerError.unavailable }

        do {
            let remote = try await attempt(link.tracker, "read entry") {
                try await service.entry(remoteId: link.remoteId, token: $0)
            }

            let automatic = link.pendingStatus == nil || link.pendingStatus == .reading

            guard remote.status != .completed || !automatic else {
                var settled = remote
                settled.status = .completed
                try await store(settled, on: link, clearingQueue: true, force: true)
                return
            }

            let target = Self.clamp(
                max(remote.progress, link.pendingProgress ?? 0),
                to: remote.totalChapters ?? link.totalChapters
            )

            var result = remote

            if target > remote.progress {
                result = try await write(
                    TrackerUpdate(remoteId: link.remoteId, entryId: remote.entryId, progress: target),
                    service: service,
                    tracker: link.tracker,
                    existing: remote
                )
            }

            if let status = link.pendingStatus, status != result.status {
                result = try await write(
                    TrackerUpdate(remoteId: link.remoteId, entryId: result.entryId, status: status),
                    service: service,
                    tracker: link.tracker,
                    existing: result
                )
            }

            try await store(result, on: link, clearingQueue: true)
        } catch {
            try await record(failure: error, on: link)
            throw error
        }
    }

    // MARK: Writing

    private func write(
        _ update: TrackerUpdate,
        service: any TrackerService,
        tracker: Tracker,
        existing: TrackerEntry
    ) async throws -> TrackerEntry {
        guard update.progress != nil || update.status != nil || update.score != nil || update.startDate != nil else {
            return existing
        }

        let fields = [
            update.progress.map { "progress=\($0)" },
            update.status.map { "status=\($0.rawValue)" },
            update.score.map { "score=\($0)" },
            update.startDate.map { _ in "startDate" }
        ].compactMap { $0 }.joined(separator: " ")

        return try await attempt(tracker, "write \(fields)") { try await service.save(update, token: $0) }
    }

    private func store(
        _ entry: TrackerEntry,
        on link: SeriesTrackerRecord,
        clearingQueue: Bool,
        force: Bool = false
    ) async throws {
        guard let id = link.id else { return }

        let began = Date.now
        defer { log.log("[\(link.tracker.rawValue)] store in \(Timing.ms(began))", category: "trackers.timing") }

        try await database.writer.write { db in
            guard var row = try SeriesTrackerRecord.fetchOne(db, key: id.rawValue) else { return }

            row.remoteEntryId = entry.entryId ?? row.remoteEntryId
            if !entry.title.isEmpty { row.remoteTitle = entry.title }
            row.remoteStatus = entry.status ?? row.remoteStatus
            row.remoteProgress = entry.progress
            row.remoteScore = entry.score
            row.totalChapters = entry.totalChapters ?? row.totalChapters
            row.syncedDate = .now
            row.attemptedDate = .now
            row.syncError = nil

            if clearingQueue {
                if force || (row.pendingProgress.map { $0 <= entry.progress } ?? false) {
                    row.pendingProgress = nil
                }
                if force || (row.pendingStatus.map { $0 == entry.status } ?? false) {
                    row.pendingStatus = nil
                }
            }

            try row.update(db)
        }
    }

    private func record(failure: Error, on link: SeriesTrackerRecord) async throws {
        guard let id = link.id else { return }

        let reason = (failure as? TrackerError)?.errorDescription
            ?? (failure as? LocalizedError)?.errorDescription
            ?? "Sync failed"

        log.log("[\(link.tracker.rawValue)] \(link.remoteTitle) - \(reason)", category: "trackers")

        let blames = (failure as? TrackerError)?.isTerminal != true

        try await database.writer.write { db in
            _ = try SeriesTrackerRecord
                .filter(key: id.rawValue)
                .updateAll(db, [
                    SeriesTrackerRecord.Columns.attemptedDate.set(to: Date.now),
                    SeriesTrackerRecord.Columns.syncError.set(to: blames ? reason : nil)
                ])
        }
    }

    // MARK: Helpers

    private func service(for tracker: Tracker) throws -> any TrackerService {
        guard let service = services[tracker] else { throw TrackerError.unavailable }
        return service
    }

    private func attempt<Value>(
        _ tracker: Tracker,
        _ label: String = "request",
        _ work: (String) async throws -> Value
    ) async throws -> Value {
        let began = Date.now
        let token = try await authority.token(for: tracker)
        let acquired = Date.now
        log.log(
            "[\(tracker.rawValue)] \(label) token in \(Timing.ms(began, acquired))",
            category: "trackers.timing"
        )

        do {
            let value = try await work(token)
            log.log(
                "[\(tracker.rawValue)] \(label) in \(Timing.ms(acquired)) (token \(Timing.ms(began, acquired)))",
                category: "trackers.timing"
            )
            return value
        } catch TrackerError.reauthenticationRequired {
            log.log(
                "[\(tracker.rawValue)] \(label) rejected the token after \(Timing.ms(acquired)) - recovering",
                category: "trackers.timing"
            )
            let recovering = Date.now
            let fresh = try await authority.recover(tracker)
            log.log(
                "[\(tracker.rawValue)] recovered in \(Timing.ms(recovering))",
                category: "trackers.timing"
            )
            return try await work(fresh)
        }
    }

    private static func clamp(_ progress: Int, to total: Int?) -> Int {
        guard let total, total > 0 else { return max(0, progress) }
        return min(max(0, progress), total)
    }

    private static func startDate(for series: SeriesRecord.ID, in db: Database) throws -> Date? {
        if let earliest = try Date.fetchOne(db, sql: """
            SELECT MIN(\(ReadingEventRecord.Columns.occurredDate.name))
            FROM \(ReadingEventRecord.databaseTableName)
            WHERE \(ReadingEventRecord.Columns.seriesId.name) = ?
            """, arguments: [series.rawValue]) {
            return earliest
        }

        let added = try SeriesRecord.fetchOne(db, key: series.rawValue)?.addedDate
        return added == .distantPast ? nil : added
    }
}

enum Timing {
    static func ms(_ from: Date, _ to: Date = .now) -> String {
        "\(Int(to.timeIntervalSince(from) * 1000))ms"
    }
}
