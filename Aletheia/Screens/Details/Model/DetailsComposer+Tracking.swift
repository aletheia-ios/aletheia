//
//  DetailsComposer+Tracking.swift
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
    final class Tracking: DetailsApplying, DetailsWriting {
        private(set) var links: [Link] = []

        private(set) var furthest = 0

        private(set) var writing: Set<Tracker> = []

        var saving: Bool { !writing.isEmpty }
        private(set) var failure: Failure?

        @ObservationIgnored private var seriesId: SeriesRecord.ID?

        @ObservationIgnored private var seriesTitles: [String] = []

        private let host: Compositor.Trackers
        private let database: DatabaseClient

        init(host: Compositor.Trackers, database: DatabaseClient) {
            self.host = host
            self.database = database
        }

        func apply(_ stored: Stored) {
            seriesId = stored.series.id

            let mapped = stored.trackers.compactMap { row -> Link? in
                guard let id = row.id else { return nil }

                return Link(
                    id: id.rawValue,
                    tracker: row.tracker,
                    remoteId: row.remoteId,
                    remoteTitle: row.remoteTitle,
                    status: row.remoteStatus,
                    progress: row.remoteProgress,
                    total: row.totalChapters,
                    score: row.remoteScore,
                    scoreFormat: format(for: row.tracker),
                    syncedDate: row.syncedDate,
                    attemptedDate: row.attemptedDate,
                    failureReason: row.syncError,
                    queued: row.pendingProgress != nil
                )
            }

            if links != mapped { links = mapped }
            if furthest != stored.furthest { furthest = stored.furthest }

            seriesTitles = [stored.entry.title] + stored.titles.map(\.value)
        }

        func clear() {
            failure = nil
        }

        var accounts: [Tracker] {
            Tracker.allCases.filter { host.accounts[$0] != nil }
        }

        var needingSignIn: Set<Tracker> {
            host.needingSignIn
        }

        var syncing: Set<Tracker> {
            guard let seriesId else { return [] }
            return host.syncing(series: seriesId.rawValue)
        }

        func format(for tracker: Tracker) -> ScoreFormat {
            tracker.fixedScoreFormat ?? host.accounts[tracker]?.scoreFormat ?? .point10
        }

        func search(
            _ tracker: Tracker,
            query: String,
            adult: Bool
        ) async throws -> [TrackerCandidate] {
            #if DEBUG
                try await DemoMode.park("details-tracker-link")
                try DemoMode.fault("details-tracker-link")
            #endif

            return try await host.search(tracker, query: query, adult: adult)
        }

        func conflicts(_ tracker: Tracker) async -> [Int64: String] {
            await Self.conflicts(tracker, excluding: seriesId, in: database)
        }

        private static func conflicts(
            _ tracker: Tracker,
            excluding current: SeriesRecord.ID?,
            in database: DatabaseClient
        ) async -> [Int64: String] {
            (try? await database.reader.read { db -> [Int64: String] in
                let rows =
                    try SeriesTrackerRecord
                    .filter(SeriesTrackerRecord.Columns.tracker == tracker.rawValue)
                    .fetchAll(db)
                    .filter { $0.seriesId != current }

                guard !rows.isEmpty else { return [:] }

                let titles =
                    try RichfulEntryView
                    .filter(
                        rows.map(\.seriesId.rawValue).contains(RichfulEntryView.Columns.seriesId)
                    )
                    .fetchAll(db)
                    .reduce(into: [Int64: String]()) { out, entry in
                        out[entry.seriesId] = entry.title
                    }

                return rows.reduce(into: [Int64: String]()) { out, row in
                    out[row.remoteId] = titles[row.seriesId.rawValue] ?? "another series"
                }
            }) ?? [:]
        }

        enum Match: Equatable {
            case searching
            case found(TrackerCandidate)
            case unmatched(count: Int)
        }

        private(set) var matches: [Tracker: Match] = [:]

        @ObservationIgnored private var searches: [Tracker: Task<Search, Never>] = [:]

        struct Search: Sendable {
            var results: [TrackerCandidate] = []
            var conflicts: [Int64: String] = [:]
            var failed = false
        }

        func prefetch(adult: Bool) {
            for tracker in accounts where searches[tracker] == nil {
                guard !links.contains(where: { $0.tracker == tracker }) else { continue }
                guard let query = seriesTitles.first, !query.isEmpty else { continue }

                matches[tracker] = .searching

                let search = Task { [host, database, current = seriesId] in
                    async let claimed = Self.conflicts(tracker, excluding: current, in: database)
                    guard let found = try? await host.search(tracker, query: query, adult: adult)
                    else {
                        return Search(failed: true)
                    }
                    return Search(results: found, conflicts: await claimed)
                }
                searches[tracker] = search

                let titles = seriesTitles
                Task { [weak self] in
                    let outcome = await search.value
                    guard let self else { return }
                    self.matches[tracker] = Self.match(outcome, against: titles)
                }
            }
        }

        nonisolated static func match(_ outcome: Search, against titles: [String]) -> Match? {
            guard !outcome.failed else { return nil }

            var exact = outcome.results.filter { candidate in
                outcome.conflicts[candidate.id] == nil
                    && titles.contains { Similarity.score($0, candidate.title) == 1 }
            }

            if exact.count > 1 { exact.removeAll(where: \.isNovel) }

            if exact.count == 1, let only = exact.first { return .found(only) }

            if outcome.results.count == 1, let only = outcome.results.first,
                outcome.conflicts[only.id] == nil, !only.isNovel
            {
                return .found(only)
            }
            return .unmatched(count: outcome.results.count)
        }

        func prefetched(_ tracker: Tracker) async -> Search? {
            guard let task = searches[tracker] else { return nil }
            let outcome = await task.value
            return outcome.failed ? nil : outcome
        }

        func autoLink(_ tracker: Tracker, candidate: TrackerCandidate) async {
            writing.insert(tracker)
            defer { writing.remove(tracker) }

            do {
                #if DEBUG
                    try DemoMode.fault("details-tracking")
                #endif

                let existing = try await entry(tracker, remoteId: candidate.id)
                let status = existing.status ?? .planning

                try await link(
                    candidate,
                    on: tracker,
                    update: TrackerUpdate(
                        remoteId: candidate.id,
                        entryId: existing.entryId,
                        status: status
                    ),
                    status: status
                )
                matches[tracker] = nil
            } catch {
                AppLog.shared.log("tracker link failed - \(error)", category: .trackers)
                failure = Failure(error, fallback: "Couldn't Link")
            }
        }

        func resolve(_ text: String, on tracker: Tracker) async -> TrackerCandidate? {
            guard let id = tracker.remoteId(in: text) else { return nil }
            guard let entry = try? await host.entry(tracker, remoteId: id) else { return nil }

            return TrackerCandidate(
                id: entry.remoteId,
                title: entry.title,
                totalChapters: entry.totalChapters
            )
        }

        func entry(_ tracker: Tracker, remoteId: Int64) async throws -> TrackerEntry {
            #if DEBUG
                try await DemoMode.park("details-tracker-candidate")
                try DemoMode.fault("details-tracker-candidate")
            #endif

            return try await host.entry(tracker, remoteId: remoteId)
        }

        func link(
            _ candidate: TrackerCandidate,
            on tracker: Tracker,
            update: TrackerUpdate,
            status: Status
        ) async throws {
            guard let seriesId else { return }

            writing.insert(tracker)
            defer { writing.remove(tracker) }

            try await host.link(
                series: seriesId,
                tracker: tracker,
                candidate: candidate,
                status: update.status ?? status,
                update: update
            )
        }

        func unlink(_ link: Link, removeRemote: Bool) async {
            guard let row = try? await record(link) else { return }

            writing.insert(link.tracker)
            defer { writing.remove(link.tracker) }

            do {
                #if DEBUG
                    try DemoMode.fault("details-tracking")
                #endif

                try await host.unlink(row, removeRemote: removeRemote)
            } catch {
                AppLog.shared.log("tracker unlink failed - \(error)", category: .trackers)
                failure = Failure(error, fallback: "Couldn't Unlink")
            }
        }

        func edit(_ link: Link, update: TrackerUpdate) async throws {
            guard let row = try await record(link) else { throw TrackerError.unavailable }

            writing.insert(link.tracker)
            defer { writing.remove(link.tracker) }

            #if DEBUG
                try DemoMode.fault("details-tracker-edit")
            #endif

            try await host.edit(row, update: update)
        }

        func retry(_ link: Link) async {
            guard let row = try? await record(link) else { return }
            host.retry(row)
        }

        func push() async {
            guard let seriesId else { return }

            do {
                try await database.writer.write { db in
                    try SeriesTrackerRecord.enqueue(for: seriesId, in: db)
                }
            } catch {
                AppLog.shared.log("tracker enqueue failed - \(error)", category: .trackers)
                failure = Failure(error, fallback: "Couldn't Sync")
                return
            }

            host.flush()
        }

        private func record(_ link: Link) async throws -> SeriesTrackerRecord? {
            try await database.reader.read { db in
                try SeriesTrackerRecord.fetchOne(db, key: link.id)
            }
        }
    }
}

extension DetailsComposer {
    func catchUp(to link: Tracking.Link) async {
        await catchUp(to: link.progress)
    }

    func catchUp(to progress: Int) async {
        let numbers = chapters.chapters
            .map(\.number)
            .filter { $0 <= Double(progress) }

        await chapters.mark(read: true, numbers: numbers)
    }
}

extension DetailsComposer.Tracking {
    struct Link: Identifiable, Hashable {
        let id: Int64
        let tracker: Tracker
        let remoteId: Int64
        let remoteTitle: String
        let status: Status?
        let progress: Int
        let total: Int?

        let score: Int?
        let scoreFormat: ScoreFormat

        let syncedDate: Date

        let attemptedDate: Date
        let failureReason: String?

        let queued: Bool

        var url: URL? { tracker.url(for: remoteId) }

        var failing: Bool { failureReason != nil }

        func behind(_ local: Int) -> Bool {
            local > progress + 1
        }

        var summary: String {
            var parts: [String] = []
            parts.append(total.map { "\(progress) of \($0)" } ?? "\(progress) read")
            if let score, score > 0 { parts.append(scoreFormat.label(for: score)) }
            return parts.joined(separator: " · ")
        }

        var synced: Date? {
            syncedDate > .distantPast ? syncedDate : nil
        }
    }
}

extension DetailsComposer.Tracking {
    nonisolated static func reconcile(
        links: [Link], local: Int, syncing: Set<Tracker>
    ) -> TrackerReconcile? {
        guard let furthest = links.map(\.progress).max() else { return nil }

        if furthest > local { return .pull(furthest) }

        let stale = links.filter { $0.behind(local) && !$0.queued && !syncing.contains($0.tracker) }
        return stale.isEmpty ? nil : .push(local)
    }
}
