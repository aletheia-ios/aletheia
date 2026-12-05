//
//  ActivityViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

@MainActor
@Observable
final class ActivityViewModel {
    private let database: DatabaseClient

    private(set) var snapshot: Snapshot?
    private(set) var failure: Failure?

    @ObservationIgnored private var stream: Task<Void, Never>?

    init(database: DatabaseClient) {
        self.database = database
    }

    func observe() {
        guard stream == nil else { return }

        #if DEBUG
            if DemoMode.holds("activity") { return }
        #endif

        stream = Task { [weak self, database] in
            let observation =
                ValueObservation
                .tracking { db in
                    #if DEBUG
                        try DemoMode.fault("activity")
                    #endif
                    return try Self.stored(in: db)
                }
                .removeDuplicates()

            do {
                for try await var stored in observation.values(in: database.reader) {
                    guard let self, !Task.isCancelled else { break }
                    if let previous = self.snapshot,
                        previous.downloadedChapters == stored.downloadedChapters
                    {
                        stored.downloadedBytes = previous.downloadedBytes
                    } else if stored.downloadedChapters > 0 {
                        stored.downloadedBytes = await Self.measureDownloads()
                    }
                    guard !Task.isCancelled else { break }
                    self.snapshot = stored
                    self.failure = nil
                }
            } catch {
                guard let self else { return }
                self.failure = Failure(error, fallback: "Couldn't Load Activity")
                AppLog.shared.log(
                    "activity observation failed - \(error)", level: .error, category: .app)
            }
        }
    }

    func retry() {
        stream?.cancel()
        stream = nil
        failure = nil
        observe()
    }

    // MARK: Query

    nonisolated private static func stored(in db: Database) throws -> Snapshot {
        let lastChecked = try Date.fetchOne(
            db,
            sql: """
                SELECT MAX(o.\(OriginRecord.Columns.chaptersFetchedDate.name))
                FROM \(OriginRecord.databaseTableName) o
                JOIN \(SeriesRecord.databaseTableName) s ON s.id = o.\(OriginRecord.Columns.seriesId.name)
                WHERE s.\(SeriesRecord.Columns.inLibrary.name) = 1
                """
        ).flatMap { $0 > Date(timeIntervalSince1970: 0) ? $0 : nil }

        let downloadedChapters =
            try Int.fetchOne(
                db,
                sql: """
                    SELECT COUNT(*)
                    FROM \(ChapterRecord.databaseTableName)
                    WHERE \(ChapterRecord.Columns.path.name) IS NOT NULL
                    """
            ) ?? 0

        let failingSources =
            try Int.fetchOne(
                db,
                sql: """
                    SELECT COUNT(*)
                    FROM \(OriginRecord.databaseTableName) o
                    JOIN \(SeriesRecord.databaseTableName) s ON s.id = o.\(OriginRecord.Columns.seriesId.name)
                    WHERE o.\(OriginRecord.Columns.fetchError.name) IS NOT NULL
                      AND s.\(SeriesRecord.Columns.inLibrary.name) = 1
                    """
            ) ?? 0

        let resolved = try VisibilityGate.resolve(in: db)
        let hidden = resolved.activity.filter { $0.value == .hidden }.map(\.key)
        let bookmarkedPanels =
            try PanelBookmarkRecord
            .filter(!hidden.contains(PanelBookmarkRecord.Columns.seriesId))
            .fetchCount(db)

        return Snapshot(
            lastChecked: lastChecked,
            downloadedChapters: downloadedChapters,
            downloadedBytes: 0,
            failingSources: failingSources,
            bookmarkedPanels: bookmarkedPanels,
            concealed: try VisibilityGate.concealed(in: db, resolved: resolved)
        )
    }

    @concurrent
    private static func measureDownloads() async -> Int64 {
        downloadsSize()
    }

    nonisolated private static func downloadsSize() -> Int64 {
        let fileManager = FileManager.default
        guard
            let enumerator = fileManager.enumerator(
                at: Constants.Paths.downloads,
                includingPropertiesForKeys: [.fileAllocatedSizeKey, .isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
        else { return 0 }

        var total: Int64 = 0
        for case let url as URL in enumerator {
            guard
                let values = try? url.resourceValues(
                    forKeys: [.fileAllocatedSizeKey, .isDirectoryKey]),
                values.isDirectory != true
            else { continue }

            total += Int64(values.fileAllocatedSize ?? 0)
        }
        return total
    }

}

// MARK: - Snapshot

extension ActivityViewModel {
    struct Snapshot: Equatable, Sendable {
        let lastChecked: Date?
        let downloadedChapters: Int
        var downloadedBytes: Int64
        let failingSources: Int
        let bookmarkedPanels: Int
        let concealed: VisibilityGate.Concealed
    }

}
