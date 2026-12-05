//
//  ReaderTrackers.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation
import GRDB
import Tagged

@MainActor
final class ReaderTrackers {
    private let database: DatabaseClient
    private let seriesId: SeriesRecord.ID
    private let service: Compositor.Trackers
    private let progress: ReadingProgress

    private weak var status: (any SeparatorStatus)?

    private var rows: [ReaderSeparatorModel.Tracker] = []
    private var awaiting: Set<ReaderChapter.ID> = []
    private var watching: Task<Void, Never>?

    init(
        database: DatabaseClient,
        seriesId: SeriesRecord.ID,
        service: Compositor.Trackers,
        progress: ReadingProgress
    ) {
        self.database = database
        self.seriesId = seriesId
        self.service = service
        self.progress = progress
    }

    func attach(_ status: any SeparatorStatus) {
        self.status = status
    }

    func load(_ links: [SeriesTrackerRecord]) {
        rows =
            links
            .sorted { $0.tracker.rawValue < $1.tracker.rawValue }
            .map { link in
                ReaderSeparatorModel.Tracker(
                    id: link.tracker.rawValue,
                    name: link.tracker.name,
                    icon: link.tracker.icon,
                    state: .queued
                )
            }
    }

    func watch() {
        guard !rows.isEmpty, watching == nil else { return }

        watching = Task { [weak self, database, seriesId] in
            let observation = ValueObservation.tracking { db in
                try ReaderQueries.trackerLinks(series: seriesId).fetchAll(db)
            }

            do {
                for try await links in observation.values(in: database.reader) {
                    guard let self else { return }
                    self.settle(links)
                }
            } catch {
                AppLog.shared.log(
                    "tracker observation failed: \(error)", category: .reader)
            }
        }
    }

    func stop() {
        watching?.cancel()
        watching = nil
    }

    func applyDefaults(mode: IncognitoMode) {
        let state: ReaderSeparatorModel.Tracker.State = mode.updatesTrackers ? .queued : .paused
        status?.setTrackers(
            rows.map { row in
                var row = row
                row.state = state
                return row
            })
    }

    func mark(_ chapter: ReaderChapter, links: [SeriesTrackerRecord]) {
        guard !rows.isEmpty else { return }

        var waiting = false

        for row in rows {
            let tracker = Tracker(rawValue: row.id)
            let link = tracker.flatMap { value in links.first { $0.tracker == value } }

            guard let link, let tracker else {
                status?.setTrackerState(.skipped, for: chapter.id, service: row.id)
                continue
            }

            let state = Self.initialState(
                of: link,
                stalled: service.needingSignIn.contains(tracker)
            )
            waiting = post(state, for: chapter.id, service: row.id) || waiting
        }

        if waiting { awaiting.insert(chapter.id) }
    }

    func pause(on chapter: ReaderChapter.ID) {
        for row in rows {
            status?.setTrackerState(.paused, for: chapter, service: row.id)
        }
        awaiting.remove(chapter)
    }

    func retry(_ name: String, on chapter: ReaderChapter.ID, mode: IncognitoMode) {
        guard mode.updatesTrackers else {
            pause(on: chapter)
            return
        }

        guard let tracker = Tracker(rawValue: name),
            rows.contains(where: { $0.id == name })
        else { return }

        status?.setTrackerState(.loading, for: chapter, service: name)
        awaiting.insert(chapter)

        Task { [seriesId, database, service] in
            guard
                let link = try? await database.reader.read({ db in
                    try ReaderQueries.trackerLinks(series: seriesId)
                        .filter(SeriesTrackerRecord.Columns.tracker == tracker.rawValue)
                        .fetchOne(db)
                }) ?? nil
            else { return }

            service.retry(link)
        }
    }

    private func settle(_ links: [SeriesTrackerRecord]) {
        guard !awaiting.isEmpty else { return }

        for chapter in Array(awaiting) {
            guard let number = progress.number(of: ChapterRecord.ID(rawValue: chapter)) else {
                awaiting.remove(chapter)
                continue
            }

            var waiting = false
            for link in links {
                let state = Self.state(
                    of: link, forChapter: number,
                    stalled: service.needingSignIn.contains(link.tracker))
                waiting = post(state, for: chapter, service: link.tracker.rawValue) || waiting
            }

            if !waiting { awaiting.remove(chapter) }
        }
    }

    private func post(
        _ state: ReaderSeparatorModel.Tracker.State,
        for chapter: ReaderChapter.ID,
        service name: String
    ) -> Bool {
        status?.setTrackerState(state, for: chapter, service: name)
        return state == .loading
    }

    nonisolated static func initialState(
        of link: SeriesTrackerRecord,
        stalled: Bool
    ) -> ReaderSeparatorModel.Tracker.State {
        state(of: link, stalled: stalled) ?? .skipped
    }

    nonisolated static func state(
        of link: SeriesTrackerRecord,
        forChapter number: Double,
        stalled: Bool
    ) -> ReaderSeparatorModel.Tracker.State {
        if let state = state(of: link, stalled: stalled) { return state }
        return Double(link.remoteProgress) >= number.rounded(.down) ? .tracked : .skipped
    }

    private nonisolated static func state(
        of link: SeriesTrackerRecord,
        stalled: Bool
    ) -> ReaderSeparatorModel.Tracker.State? {
        if let reason = link.syncError { return .errored(reason) }
        if stalled { return .signedOut }
        if link.isDirty { return .loading }
        return nil
    }
}
