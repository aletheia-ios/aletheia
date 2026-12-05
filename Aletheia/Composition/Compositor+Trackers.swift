//
//  Compositor+Trackers.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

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
        private(set) var summaries: [Tracker: Summary] = [:]

        struct Sync: Hashable, Sendable {
            let series: Int64
            let tracker: Tracker
        }

        struct Summary: Equatable, Sendable {
            let linked: Int
            let pending: Int
            let failing: Int
            let synced: Date?
        }

        private(set) var deadAccounts: Set<Tracker> = []

        private(set) var strandedAccounts: Set<Tracker> = []

        private(set) var strandedSeries = 0

        var needingSignIn: Set<Tracker> {
            let stranded = accounts.filter { $0.value.needsReauthentication }.keys
            return Set(stranded)
                .union(deadAccounts.filter { accounts[$0] != nil })
                .union(strandedAccounts.filter { accounts[$0] == nil })
        }

        @ObservationIgnored private(set) var drains: [Tracker: Task<Void, Never>] = [:]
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
            self.worker = TrackerSyncer(
                database: database, authority: authority, services: services, log: log)
            self.log = log
        }

        // MARK: Accounts

        func hydrate() {
            accounts = authority.accounts()
        }

        func authorization(for tracker: Tracker) throws -> TrackerAuthority.Authorization {
            try authority.authorization(for: tracker)
        }

        func complete(_ callback: URL, with authorization: TrackerAuthority.Authorization)
            async throws
        {
            let credential = try await authority.complete(callback, with: authorization)
            accounts[authorization.tracker] = credential
            deadAccounts.remove(authorization.tracker)
            strandedAccounts.remove(authorization.tracker)
            schedule()
        }

        func signIn(token: String, for tracker: Tracker) async throws {
            let credential = try await authority.signIn(token: token, for: tracker)
            accounts[tracker] = credential
            deadAccounts.remove(tracker)
            strandedAccounts.remove(tracker)
            schedule()
        }

        func refreshProfiles() async {
            let refreshed = await withTaskGroup(of: (Tracker, TrackerCredential)?.self) { group in
                for tracker in accounts.keys where !needingSignIn.contains(tracker) {
                    group.addTask { [authority, log] in
                        do {
                            return (tracker, try await authority.refreshProfile(tracker))
                        } catch {
                            log.log(
                                "[\(tracker.rawValue)] profile refresh failed - \(error)",
                                category: .trackers)
                            return nil
                        }
                    }
                }
                return await group.reduce(into: [Tracker: TrackerCredential]()) {
                    if let pair = $1 { $0[pair.0] = pair.1 }
                }
            }

            for (tracker, credential) in refreshed where accounts[tracker] != nil {
                accounts[tracker] = credential
            }
        }

        func signOut(_ tracker: Tracker) async {
            await authority.signOut(tracker)
            accounts[tracker] = nil
            deadAccounts.remove(tracker)
            strandedAccounts.remove(tracker)
        }

        // MARK: Draining

        func restore() {
            guard watch == nil else { return }

            watch = Task { [weak self, database] in
                let observation = ValueObservation.tracking { db in
                    try SeriesTrackerRecord
                        .filter(
                            SeriesTrackerRecord.Columns.pendingProgress != nil
                                || SeriesTrackerRecord.Columns.pendingStatus != nil
                        )
                        .fetchCount(db)
                }

                do {
                    for try await count in observation.values(in: database.reader) {
                        guard let self else { return }
                        if count != self.pending { self.pending = count }
                        if count > 0 {
                            self.schedule()
                            self.refreshCounts()
                        }
                    }
                } catch {
                    self?.log.log(
                        "tracker queue observation failed - \(error)", level: .error,
                        category: .trackers)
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
            guard drains[tracker] == nil else { return }

            drains[tracker] = Task { [weak self] in
                await self?.run(tracker)
                self?.drains[tracker] = nil
            }
        }

        private func run(_ tracker: Tracker) async {
            defer { refreshCounts() }
            let failures = AppLog.Failures()
            var completed = 0
            var failed = 0
            defer {
                failures.finish(category: .trackers, log: log)
                if completed + failed > 0 {
                    log.log(
                        "[\(tracker.rawValue)] sync done, \(completed) ok / \(failed) failed",
                        category: .trackers
                    )
                }
            }

            var processed: Set<Int64> = []
            var lastPush: Date?

            while !Task.isCancelled {
                let pending: [SeriesTrackerRecord]
                do {
                    pending = try await database.reader.read {
                        try SeriesTrackerRecord.dirty(for: tracker, in: $0)
                    }
                } catch {
                    log.log(
                        "[\(tracker.rawValue)] drain failed to read queue - \(error)",
                        level: .error, category: .trackers)
                    return
                }

                let links = pending.filter {
                    $0.id.map { !processed.contains($0.rawValue) } ?? false
                }
                guard !links.isEmpty else { return }

                guard let credential = accounts[tracker] else { return }

                guard !credential.needsReauthentication else {
                    if deadAccounts.insert(tracker).inserted {
                        log.log(
                            "[\(tracker.rawValue)] needs reauthentication - lane halted",
                            level: .warning, category: .trackers)
                    }
                    return
                }

                log.log(
                    "[\(tracker.rawValue)] draining \(links.count) push(es)", level: .debug,
                    category: .trackers)

                for link in links {
                    guard let id = link.id?.rawValue else { continue }
                    processed.insert(id)

                    let mark = Sync(series: link.seriesId.rawValue, tracker: tracker)
                    active.insert(mark)
                    defer { active.remove(mark) }

                    if let lastPush {
                        await pace(tracker, since: lastPush)
                    }

                    do {
                        try await worker.push(link)
                        completed += 1
                        lastPush = .now
                    } catch let error as TrackerError where error.isTerminal {
                        failed += 1
                        log.log(
                            "[\(tracker.rawValue)] lane halted - \(error)",
                            category: .trackers)
                        deadAccounts.insert(tracker)
                        hydrate()
                        return
                    } catch {
                        guard !Failure.isCancellation(error) else { return }
                        failed += 1
                        if error is DatabaseError {
                            failures.record(
                                "tracker sync state failed - \(tracker.rawValue), \(error)",
                                category: .trackers, log: log)
                        }
                        lastPush = .now
                        continue
                    }
                }
            }
        }

        private func pace(_ tracker: Tracker, since last: Date) async {
            let spacing: Duration =
                switch tracker {
                case .anilist: .milliseconds(60_000 / Constants.Trackers.anilistRequestsPerMinute)
                case .myAnimeList: Constants.Trackers.malRequestSpacing
                case .mangaBaka:
                    .milliseconds(60_000 / Constants.Trackers.mangaBakaRequestsPerMinute)
                }

            let elapsed = Duration.seconds(Date.now.timeIntervalSince(last))
            guard elapsed < spacing else { return }

            try? await Task.sleep(for: spacing - elapsed)
        }

        func refreshCounts() {
            Task { [weak self, database] in
                let counts = try? await database.reader.read { db in
                    let queued =
                        SeriesTrackerRecord
                        .filter(
                            SeriesTrackerRecord.Columns.pendingProgress != nil
                                || SeriesTrackerRecord.Columns.pendingStatus != nil
                        )
                    return (
                        pending: try queued.fetchCount(db),
                        failing:
                            try SeriesTrackerRecord
                            .filter(SeriesTrackerRecord.Columns.syncError != nil)
                            .fetchCount(db),
                        waiting: try Row.fetchAll(
                            db,
                            queued
                                .select(
                                    SeriesTrackerRecord.Columns.tracker,
                                    SeriesTrackerRecord.Columns.seriesId
                                )
                                .distinct()
                        )
                        .compactMap { row -> (tracker: Tracker, series: Int64)? in
                            guard let tracker = Tracker(rawValue: row["tracker"]) else {
                                return nil
                            }
                            return (tracker, row["seriesId"])
                        },
                        summaries: try Row.fetchAll(
                            db,
                            SeriesTrackerRecord
                                .select(
                                    SeriesTrackerRecord.Columns.tracker,
                                    count(SeriesTrackerRecord.Columns.id).forKey("linked"),
                                    sum(
                                        SeriesTrackerRecord.Columns.pendingProgress != nil
                                            || SeriesTrackerRecord.Columns.pendingStatus != nil
                                    ).forKey("pending"),
                                    sum(SeriesTrackerRecord.Columns.syncError != nil)
                                        .forKey("failing"),
                                    max(SeriesTrackerRecord.Columns.syncedDate).forKey("synced")
                                )
                                .group(SeriesTrackerRecord.Columns.tracker)
                        )
                        .reduce(into: [Tracker: Summary]()) { result, row in
                            guard let tracker = Tracker(rawValue: row["tracker"]) else { return }
                            let synced: Date? = row["synced"]
                            result[tracker] = Summary(
                                linked: row["linked"],
                                pending: row["pending"] ?? 0,
                                failing: row["failing"] ?? 0,
                                synced: synced.flatMap { $0 > .distantPast ? $0 : nil }
                            )
                        }
                    )
                }
                guard let self, let counts else { return }
                if counts.pending != self.pending { self.pending = counts.pending }
                if counts.failing != self.failing { self.failing = counts.failing }
                if counts.summaries != self.summaries { self.summaries = counts.summaries }

                let stranded = Set(
                    counts.waiting.map(\.tracker).filter { self.accounts[$0] == nil }
                )
                if stranded != self.strandedAccounts { self.strandedAccounts = stranded }

                let titles = Set(
                    counts.waiting.filter { stranded.contains($0.tracker) }.map(\.series)
                ).count
                if titles != self.strandedSeries { self.strandedSeries = titles }
            }
        }

        // MARK: One series

        func search(_ tracker: Tracker, query: String, adult: Bool) async throws
            -> [TrackerCandidate]
        {
            try await worker.search(tracker, query: query, adult: adult)
        }

        func entry(_ tracker: Tracker, remoteId: Int64) async throws -> TrackerEntry {
            try await worker.remote(tracker, remoteId: remoteId)
        }

        func list(_ tracker: Tracker) async throws -> [TrackerListEntry] {
            try await worker.list(tracker)
        }

        func refreshMetadata(_ link: SeriesTrackerRecord, failureLog: AppLog.Failures? = nil) async
            -> MetadataOutcome
        {
            await worker.refreshMetadata(link, failureLog: failureLog)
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
                if error is DatabaseError {
                    log.log("tracker edit state failed - \(error)", category: .trackers)
                }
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
            retry(link.tracker)
        }

        func retry(_ tracker: Tracker) {
            deadAccounts.remove(tracker)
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
        return try await attempt(tracker) {
            try await service.search(query, adult: adult, token: $0)
        }
    }

    func remote(_ tracker: Tracker, remoteId: Int64) async throws -> TrackerEntry {
        let service = try service(for: tracker)
        return try await attempt(tracker) {
            try await service.entry(remoteId: remoteId, token: $0)
        }
    }

    func list(_ tracker: Tracker) async throws -> [TrackerListEntry] {
        guard let service = try service(for: tracker) as? BulkListingTracker else {
            throw TrackerError.unavailable
        }
        return try await attempt(tracker) { try await service.list(token: $0) }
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
                try SeriesTrackerRecord.furthest(for: series, in: db),
                try Self.startDate(for: series, in: db)
            )
        }

        let progress = max(0, update?.progress ?? max(remote.progress, local))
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
            try Self.absorb(remote, tracker: tracker, series: series, link: inserted.id, in: db)
        }

    }

    @discardableResult
    nonisolated static func absorb(
        _ entry: TrackerEntry,
        tracker: Tracker,
        series: SeriesRecord.ID,
        link: SeriesTrackerRecord.ID?,
        in db: Database
    ) throws -> Bool {
        var metadata = try MetadataRecord.adopt(
            seriesId: series,
            supplier: MetadataRecord.supplier(tracker: tracker),
            trackerId: link,
            in: db
        )

        let changed = try metadata.updateChanges(db) {
            $0.synopsis = tracker.storesProse ? (entry.synopsis ?? "") : ""
            $0.classification = entry.classification
            $0.publication = entry.publication
            $0.fetchedDate = .now
        }

        guard let metadataId = metadata.id else { return changed }

        for value in entry.titles where !value.isEmpty {
            _ = try TitleRecord.findOrCreate(
                TitleRecord(id: nil, seriesId: series, metadataId: metadataId, value: value),
                in: db
            )
        }

        for url in entry.covers {
            _ = try CoverRecord.findOrCreate(
                CoverRecord(id: nil, seriesId: series, metadataId: metadataId, url: url, path: nil),
                in: db
            )
        }

        for name in entry.tags {
            try TagRecord.attach(name, to: series, in: db)
        }

        return changed
    }

    func refreshMetadata(_ link: SeriesTrackerRecord, failureLog: AppLog.Failures? = nil) async
        -> MetadataOutcome
    {
        do {
            let entry = try await remote(link.tracker, remoteId: link.remoteId)
            let changed = try await database.writer.write { db in
                let absorbed = try Self.absorb(
                    entry, tracker: link.tracker, series: link.seriesId, link: link.id, in: db)

                guard let id = link.id, !entry.title.isEmpty else { return absorbed }
                let retitled =
                    try SeriesTrackerRecord
                    .filter(key: id.rawValue)
                    .filter(SeriesTrackerRecord.Columns.remoteTitle != entry.title)
                    .updateAll(db, SeriesTrackerRecord.Columns.remoteTitle.set(to: entry.title))
                return absorbed || retitled > 0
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
                "tracker \(link.tracker.rawValue) metadata refresh failed - \(error)"
            if let failureLog {
                failureLog.record(message, category: .metadata, log: log)
            } else {
                log.log(message, category: .metadata)
            }
            return .failed(reason)
        }
    }

    func unlink(_ link: SeriesTrackerRecord, removeRemote: Bool) async throws {
        guard let id = link.id else { return }

        defer {
            Task { [database, log] in
                do {
                    try await database.writer.write { db in
                        _ = try SeriesTrackerRecord.deleteOne(db, key: id.rawValue)
                    }
                } catch {
                    log.log(
                        "tracker link \(id.rawValue) deletion failed - \(error)",
                        category: .trackers)
                }
            }
        }

        guard removeRemote else { return }

        guard let service = services[link.tracker],
            let token = try? await authority.token(for: link.tracker)
        else {
            return
        }

        let entry = TrackerEntry(
            remoteId: link.remoteId,
            title: link.remoteTitle,
            entryId: link.remoteEntryId
        )
        do {
            try await service.delete(entry, token: token)
        } catch {
            log.log("tracker remote deletion failed - \(error)", category: .trackers)
        }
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
            let result = try await write(
                update, service: service, tracker: link.tracker, existing: existing)
            try await store(result, on: link, clearingQueue: true)
        } catch {
            if Failure.isCancellation(error) { throw error }
            try await record(failure: error, on: link)
            throw error
        }
    }

    // MARK: Push

    func push(_ link: SeriesTrackerRecord) async throws {
        guard let service = services[link.tracker] else { throw TrackerError.unavailable }
        var link = link

        do {
            let remote = try await attempt(link.tracker) {
                try await service.entry(remoteId: link.remoteId, token: $0)
            }

            if remote.remoteId != link.remoteId {
                log.log(
                    "[\(link.tracker.rawValue)] \(link.remoteTitle) merged \(link.remoteId) -> \(remote.remoteId)",
                    category: .trackers
                )
                link.adopt(remoteId: remote.remoteId)
                try await adopt(remoteId: remote.remoteId, on: link)
            }

            let automatic = link.pendingStatus == nil || link.pendingStatus == .reading

            guard remote.status != .completed || !automatic else {
                var settled = remote
                settled.status = .completed
                try await store(settled, on: link, clearingQueue: true, force: true)
                return
            }

            let target = max(remote.progress, link.pendingProgress ?? 0)

            var result = remote

            if target > remote.progress {
                result = try await write(
                    TrackerUpdate(
                        remoteId: link.remoteId, entryId: remote.entryId, progress: target),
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
            if Failure.isCancellation(error) { throw error }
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
        guard
            update.progress != nil || update.status != nil || update.score != nil
                || update.startDate != nil
        else {
            return existing
        }

        return try await attempt(tracker) { try await service.save(update, token: $0) }
    }

    private func store(
        _ entry: TrackerEntry,
        on link: SeriesTrackerRecord,
        clearingQueue: Bool,
        force: Bool = false
    ) async throws {
        guard let id = link.id else { return }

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

    private func adopt(remoteId: Int64, on link: SeriesTrackerRecord) async throws {
        guard let id = link.id else { return }

        try await database.writer.write { db in
            guard var row = try SeriesTrackerRecord.fetchOne(db, key: id.rawValue) else { return }
            row.adopt(remoteId: remoteId)
            try row.update(db)
        }
    }

    private func record(failure: Error, on link: SeriesTrackerRecord) async throws {
        guard let id = link.id else { return }

        let reason =
            (failure as? TrackerError)?.statusLine
            ?? (failure as? LocalizedError)?.errorDescription
            ?? "Couldn't sync"

        let blames = (failure as? TrackerError)?.isTerminal != true

        try await database.writer.write { db in
            _ =
                try SeriesTrackerRecord
                .filter(key: id.rawValue)
                .updateAll(
                    db,
                    [
                        SeriesTrackerRecord.Columns.attemptedDate.set(to: Date.now),
                        SeriesTrackerRecord.Columns.syncError.set(to: blames ? reason : nil),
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
        _ work: (String) async throws -> Value
    ) async throws -> Value {
        let token = try await authority.token(for: tracker)
        do {
            return try await work(token)
        } catch TrackerError.reauthenticationRequired {
            let fresh = try await authority.recover(tracker)
            return try await work(fresh)
        }
    }

    private static func startDate(for series: SeriesRecord.ID, in db: Database) throws -> Date? {
        let lineage = try SeriesEventRecord.lineage(of: series, in: db)
        if let earliest = try Date.fetchOne(
            db,
            ReadingEventRecord
                .select(min(ReadingEventRecord.Columns.occurredDate))
                .filter(lineage.contains(ReadingEventRecord.Columns.seriesId)))
        {
            return earliest
        }

        let added = try SeriesRecord.fetchOne(db, key: series.rawValue)?.addedDate
        return added.flatMap { $0.known }
    }
}
