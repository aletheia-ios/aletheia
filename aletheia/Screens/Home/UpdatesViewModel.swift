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
    private(set) var queueConcealed = VisibilityGate.Concealed()
    private(set) var queueCovers: [Int64: URL] = [:]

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

    func observe(asOf fixed: Date? = nil) {
        guard stream == nil else { return }

        stream = Task { [weak self, database, registry] in
            let observation =
                ValueObservation
                .tracking { db -> Fetched in
                    let hiddenFromActivity = try VisibilityGate.resolve(in: db).activity
                        .filter { $0.value == .hidden }.keys
                    let excluded = try CollectionGate.hiddenFromHome(in: db)
                        .union(hiddenFromActivity)
                    let now = fixed ?? .now
                    let since =
                        Calendar.current.date(
                            byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: now))
                        ?? now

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
                    self.entries = fetched.rows.map {
                        HomeViewModel.UpdateEntry($0, assets: self.assets)
                    }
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

    func loadQueue() async {
        do {
            let (concealed, covers) = try await database.reader.read { db in
                let concealed = try VisibilityGate.concealed(in: db)
                let covers = try Row.fetchAll(
                    db,
                    EntryView
                        .select(EntryView.Columns.seriesId, EntryView.Columns.cover, EntryView.Columns.path)
                        .filter(EntryView.Columns.inLibrary == true)
                ).map { row -> (id: Int64, cover: URL?, path: String?) in
                    (row[EntryView.Columns.seriesId.name], row[EntryView.Columns.cover.name],
                     row[EntryView.Columns.path.name])
                }
                return (concealed, covers)
            }
            queueConcealed = concealed
            queueCovers = Dictionary(
                covers.compactMap { row in
                    (assets.local(for: row.path) ?? row.cover).map { (row.id, $0) }
                },
                uniquingKeysWith: { first, _ in first }
            )
        } catch {
            AppLog.shared.log("refresh queue artwork failed - \(error)", level: .error, category: .app)
        }
    }

    func markNewRead(_ seriesIds: [SeriesRecord.ID]) async {
        await HomeViewModel.markNewRead(seriesIds, database: database)
    }

    func retry() {
        stream?.cancel()
        stream = nil
        failure = nil
        observe()
    }
}
