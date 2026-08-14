//
//  DetailsComposer+Tracking.swift
//  aletheia
//
//  Created by Angelo Carasig on 12/8/2026.
//

import Foundation
import GRDB
import Tagged
import Observation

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
            try await host.search(tracker, query: query, adult: adult)
        }

        func conflicts(_ tracker: Tracker) async -> [Int64: String] {
            let current = seriesId

            return (try? await database.reader.read { db -> [Int64: String] in
                let rows = try SeriesTrackerRecord
                    .filter(SeriesTrackerRecord.Columns.tracker == tracker.rawValue)
                    .fetchAll(db)
                    .filter { $0.seriesId != current }

                guard !rows.isEmpty else { return [:] }

                let titles = try RichfulEntryView
                    .filter(rows.map(\.seriesId.rawValue).contains(RichfulEntryView.Columns.seriesId))
                    .fetchAll(db)
                    .reduce(into: [Int64: String]()) { out, entry in
                        out[entry.seriesId] = entry.title
                    }

                return rows.reduce(into: [Int64: String]()) { out, row in
                    out[row.remoteId] = titles[row.seriesId.rawValue] ?? "another series"
                }
            }) ?? [:]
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
            try await host.entry(tracker, remoteId: remoteId)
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
                try await host.unlink(row, removeRemote: removeRemote)
            } catch {
                failure = Failure(error, fallback: "Couldn't Unlink")
            }
        }

        func edit(_ link: Link, update: TrackerUpdate) async throws {
            guard let row = try await record(link) else { throw TrackerError.unavailable }

            writing.insert(link.tracker)
            defer { writing.remove(link.tracker) }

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
