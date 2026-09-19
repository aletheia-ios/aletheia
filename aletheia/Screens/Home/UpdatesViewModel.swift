//
//  UpdatesViewModel.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

@MainActor
@Observable
final class UpdatesViewModel {
    private let database: DatabaseClient
    private let assets: Compositor.Assets
    private let registry: Compositor.Registry

    private(set) var entries: [HomeViewModel.UpdateEntry]?
    private(set) var activity: [Date]?
    private(set) var failure: Failure?

    @ObservationIgnored private var stream: Task<Void, Never>?

    private enum Rule {
        static let limit = 200
    }

    private struct Fetched: Equatable {
        let rows: [HomeViewModel.UpdateRow]
        let activity: [Date]
    }

    init(database: DatabaseClient, assets: Compositor.Assets, registry: Compositor.Registry) {
        self.database = database
        self.assets = assets
        self.registry = registry
    }

    var isEmpty: Bool { entries?.isEmpty == true }

    func observe() {
        guard stream == nil else { return }

        stream = Task { [weak self, database, registry] in
            let observation =
                ValueObservation
                .tracking { db -> Fetched in
                    let excluded = try CollectionGate.hiddenFromHome(in: db)
                    let since =
                        Calendar.current.date(
                            byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: .now))
                        ?? .now

                    return Fetched(
                        rows: try HomeViewModel.updating(
                            excluded: excluded, limit: Rule.limit,
                            canRead: { $0.flatMap(registry.source(slug:)) != nil }, in: db),
                        activity: try HomeViewModel.activity(
                            excluded: excluded, since: since, in: db)
                    )
                }
                .removeDuplicates()

            do {
                for try await fetched in observation.values(in: database.reader) {
                    guard let self, !Task.isCancelled else { break }
                    self.entries = fetched.rows.map { self.entry($0) }
                    self.activity = fetched.activity
                    self.failure = nil
                }
            } catch {
                guard let self else { return }
                self.failure = Failure(error, fallback: "Couldn't Load New Chapters")
                AppLog.shared.log(
                    "updates observation failed - \(error)", level: .error, category: .app)
            }
        }
    }

    func retry() {
        stream?.cancel()
        stream = nil
        failure = nil
        observe()
    }

    private func entry(_ row: HomeViewModel.UpdateRow) -> HomeViewModel.UpdateEntry {
        HomeViewModel.UpdateEntry(
            id: SeriesRecord.ID(rawValue: row.entry.seriesId),
            title: row.entry.title,
            cover: assets.local(for: row.entry.path) ?? row.entry.cover,
            count: row.count,
            latest: row.latest,
            target: row.target,
            adult: row.entry.adult
        )
    }
}
