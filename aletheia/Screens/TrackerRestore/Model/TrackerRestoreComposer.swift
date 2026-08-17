//
//  TrackerRestoreComposer.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import Foundation
import GRDB
import Observation
import SwiftUI

@MainActor
@Observable
final class TrackerRestoreComposer {
    private let importSources: [Tracker: TrackerImportSource]
    private let searching: TrackerRestoreSearching
    private let committing: TrackerRestoreCommitting
    private let registry: Compositor.Registry
    private let database: DatabaseClient
    private let log: AppLog

    private(set) var availableSources: [Source]
    var selectedSourceSlugs: Set<String>

    var selectedTracker: Tracker

    private(set) var loading = false
    private(set) var rows: [TrackerRestoreRow] = []
    private(set) var loadFailure: String?

    var page = 0
    var filter = RowFilter.remaining {
        didSet { guard filter != oldValue else { return }; page = 0 }
    }

    private enum Layout {
        static let pageSize = 20
    }

    enum RowFilter: String, CaseIterable, Identifiable, Equatable {
        case remaining
        case linked
        case saved
        case failed

        var id: String { rawValue }

        var label: String {
            switch self {
            case .remaining: "Remaining"
            case .linked: "Already Linked"
            case .saved: "Saved"
            case .failed: "Failed"
            }
        }
    }

    init(
        importSources: [TrackerImportSource],
        searching: TrackerRestoreSearching,
        committing: TrackerRestoreCommitting,
        registry: Compositor.Registry,
        database: DatabaseClient,
        log: AppLog = .shared
    ) {
        self.importSources = Dictionary(uniqueKeysWithValues: importSources.map { ($0.tracker, $0) })
        self.selectedTracker = importSources.first?.tracker ?? .anilist
        self.searching = searching
        self.committing = committing
        self.registry = registry
        self.database = database
        self.log = log

        let defaults = UserDefaults.standard
        let unlocked = defaults.bool(forKey: Preferences.Key.bypassAdultSources)
            && defaults.bool(forKey: Preferences.Key.includeAdultSources)
        self.availableSources = unlocked ? registry.sources : registry.sources.filter { !$0.descriptor.adultOnly }

        self.selectedSourceSlugs = []
    }

    private var selectedSources: [Source] {
        availableSources.filter { selectedSourceSlugs.contains($0.descriptor.slug) }
    }

    var sourcesBySlug: [String: Source] {
        Dictionary(uniqueKeysWithValues: availableSources.map { ($0.descriptor.slug, $0) })
    }

    private var filteredRows: [TrackerRestoreRow] {
        switch filter {
        case .remaining: rows.filter { !$0.alreadyLinked && !$0.isSettled }
        case .linked: rows.filter { $0.alreadyLinked }
        case .saved: rows.filter { $0.outcome == .saved }
        case .failed: rows.filter { if case .skipped = $0.outcome { true } else { false } }
        }
    }

    var pageCount: Int {
        filteredRows.isEmpty ? 0 : (filteredRows.count + Layout.pageSize - 1) / Layout.pageSize
    }

    var currentPageRows: [TrackerRestoreRow] {
        let start = page * Layout.pageSize
        guard start < filteredRows.count else { return [] }
        return Array(filteredRows[start..<min(start + Layout.pageSize, filteredRows.count)])
    }

    func count(for filter: RowFilter) -> Int {
        switch filter {
        case .remaining: rows.count { !$0.alreadyLinked && !$0.isSettled }
        case .linked: rows.count { $0.alreadyLinked }
        case .saved: savedCount
        case .failed: rows.count { if case .skipped = $0.outcome { true } else { false } }
        }
    }

    var savedCount: Int { rows.count { $0.outcome == .saved } }
    var skippedCount: Int { count(for: .failed) }

    // MARK: Setup

    func toggleSource(_ slug: String) {
        if selectedSourceSlugs.contains(slug) {
            selectedSourceSlugs.remove(slug)
        } else {
            selectedSourceSlugs.insert(slug)
        }
    }

    func start() async {
        guard !loading, let importSource = importSources[selectedTracker] else { return }
        loading = true
        defer { loading = false }

        do {
            let entries = try await importSource.fetchLibrary()
            let linked = try await alreadyLinkedRemoteIds(among: entries.map(\.id))
            rows = entries.map { TrackerRestoreRow(entry: $0, alreadyLinked: linked.contains($0.id)) }
            loadFailure = nil
        } catch {
            loadFailure = Failure(error, fallback: "Couldn't load your list").sentence
            log.log("restore fetchLibrary failed - \(error)", level: .error, category: "restore")
        }
    }

    private func alreadyLinkedRemoteIds(among remoteIds: [Int64]) async throws -> Set<Int64> {
        guard !remoteIds.isEmpty else { return [] }

        let tracker = selectedTracker
        let rows = try await database.reader.read { db in
            try SeriesTrackerRecord
                .filter(SeriesTrackerRecord.Columns.tracker == tracker.rawValue)
                .filter(remoteIds.contains(SeriesTrackerRecord.Columns.remoteId))
                .fetchAll(db)
        }
        return Set(rows.map(\.remoteId))
    }

    // MARK: Queue

    func searchAllOnCurrentPage() async {
        let ids = currentPageRows.filter { $0.match == .idle }.map(\.id)
        for id in ids {
            await search(id)
        }
    }

    func search(_ id: Int64, query: String? = nil) async {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        let title = query ?? rows[index].entry.title
        rows[index].match = .searching
        rows[index].outcome = nil

        let match = await searching.search(title: title, in: selectedSources)

        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        rows[index].match = match
    }

    func select(_ candidate: TrackerRestoreCandidate, for id: Int64) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        rows[index].match = .found(rows[index].match.candidates, selected: candidate)
        rows[index].outcome = nil
    }

    func save(_ id: Int64) async {
        guard let index = rows.firstIndex(where: { $0.id == id }),
              let candidate = rows[index].match.selected
        else { return }

        withAnimation(.settle) { rows[index].saving = true }
        let outcome = await committing.commit(rows[index].entry, candidate: candidate, tracker: selectedTracker)

        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.settle) {
            rows[index].saving = false
            rows[index].outcome = outcome
        }
    }

    func skip(_ id: Int64) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }

        withAnimation(.settle) {
            switch rows[index].outcome {
            case .failed(let reason): rows[index].outcome = .skipped(reason)
            case .cancelled: rows[index].outcome = .skipped("Stopped")
            case .saved, .skipped: break
            case nil:
                switch rows[index].match {
                case .notFound: rows[index].outcome = .skipped("No match found.")
                case .failed(let reason): rows[index].outcome = .skipped(reason)
                case .idle, .searching, .found: break
                }
            }
        }
    }
}
