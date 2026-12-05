//
//  DownloadStorageViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

@MainActor
@Observable
final class DownloadStorageViewModel {
    private let database: DatabaseClient
    private let assets: Compositor.Assets

    private(set) var snapshot: [SeriesStorage]?
    private(set) var failure: Failure?

    @ObservationIgnored private(set) var stream: Task<Void, Never>?

    init(database: DatabaseClient, assets: Compositor.Assets) {
        self.database = database
        self.assets = assets
    }

    deinit {
        stream?.cancel()
    }

    func observe() {
        guard stream == nil else { return }

        #if DEBUG
            if DemoMode.holds("downloads-storage") { return }
        #endif

        stream = Task { [weak self, database, assets] in
            let observation =
                ValueObservation
                .tracking { db in
                    #if DEBUG
                        try DemoMode.fault("downloads-storage")
                    #endif

                    return try Self.stored(in: db)
                }
                .removeDuplicates()

            do {
                for try await stored in observation.values(in: database.reader) {
                    guard let self, !Task.isCancelled else { break }
                    self.snapshot = stored.map { row in
                        SeriesStorage(
                            id: SeriesRecord.ID(rawValue: row.seriesId),
                            title: row.title,
                            cover: assets.local(for: row.coverPath) ?? row.cover,
                            bytes: row.bytes,
                            chapterCount: row.chapterCount,
                            authors: row.authors,
                            sources: row.sources,
                            downloaded: row.downloaded,
                            sourceId: row.sourceId
                        )
                    }
                    self.failure = nil
                }
            } catch {
                guard let self else { return }
                self.failure = Failure(error, fallback: "Couldn't Load Storage")
                AppLog.shared.log(
                    "download storage observation failed - \(error)", level: .error,
                    category: .downloads)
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

    nonisolated private static func stored(in db: Database) throws -> [Row] {
        let rows = try ChapterRow.fetchAll(
            db,
            sql: """
                SELECT
                    c.\(ChapterRecord.Columns.path.name) AS chapterPath,
                    c.\(ChapterRecord.Columns.number.name) AS number,
                    src.\(SourceRecord.Columns.slug.name) AS sourceSlug,
                    o.\(OriginRecord.Columns.seriesId.name) AS seriesId,
                    e.\(EntryView.Columns.title.name) AS title,
                    e.\(EntryView.Columns.cover.name) AS cover,
                    e.\(EntryView.Columns.path.name) AS coverPath,
                    e.\(EntryView.Columns.sourceId.name) AS entrySourceId
                FROM \(ChapterRecord.databaseTableName) c
                JOIN \(OriginRecord.databaseTableName) o
                  ON o.id = c.\(ChapterRecord.Columns.originId.name)
                JOIN \(EntryView.databaseTableName) e
                  ON e.\(EntryView.Columns.seriesId.name) = o.\(OriginRecord.Columns.seriesId.name)
                LEFT JOIN \(SourceRecord.databaseTableName) src
                  ON src.id = o.\(OriginRecord.Columns.sourceId.name)
                WHERE c.\(ChapterRecord.Columns.path.name) IS NOT NULL
                """
        )

        var bySeriesId:
            [Int64: (
                title: String, cover: URL?, coverPath: String?, bytes: Int64, count: Int,
                sourceId: Int64?
            )] = [:]
        var numbers: [Int64: Set<Double>] = [:]
        var sourceCounts: [Int64: [String: Int]] = [:]

        for row in rows {
            guard let url = Constants.Paths.resolve(row.chapterPath) else { continue }
            let size = Self.size(of: url)

            if var existing = bySeriesId[row.seriesId] {
                existing.bytes += size
                existing.count += 1
                bySeriesId[row.seriesId] = existing
            } else {
                bySeriesId[row.seriesId] = (
                    row.title, row.cover, row.coverPath, size, 1, row.entrySourceId
                )
            }
            numbers[row.seriesId, default: []].insert(row.number)
            if let slug = row.sourceSlug {
                sourceCounts[row.seriesId, default: [:]][slug, default: 0] += 1
            }
        }

        let ids = Array(bySeriesId.keys)
        let authors = try authors(for: ids, in: db)
        let chapters = try chapters(for: ids, in: db)

        return
            bySeriesId
            .map { seriesId, value in
                let held = numbers[seriesId] ?? []
                return Row(
                    seriesId: seriesId,
                    title: value.title,
                    cover: value.cover,
                    coverPath: value.coverPath,
                    bytes: value.bytes,
                    chapterCount: value.count,
                    authors: authors[seriesId],
                    sources: (sourceCounts[seriesId] ?? [:])
                        .sorted { ($0.value, $1.key) > ($1.value, $0.key) }
                        .map(\.key),
                    downloaded: (chapters[seriesId] ?? []).map(held.contains),
                    sourceId: value.sourceId
                )
            }
            .sorted { $0.bytes > $1.bytes }
    }

    nonisolated private static func authors(for ids: [Int64], in db: Database) throws
        -> [Int64: String]
    {
        try GRDB.Row.fetchAll(
            db,
            RichfulEntryView
                .select(RichfulEntryView.Columns.seriesId, RichfulEntryView.Columns.authors)
                .filter(ids.contains(RichfulEntryView.Columns.seriesId))
        )
        .reduce(into: [Int64: String]()) { out, row in
            guard let authors: String = row[RichfulEntryView.Columns.authors], !authors.isEmpty
            else { return }
            out[row[RichfulEntryView.Columns.seriesId]] = authors
        }
    }

    nonisolated private static func chapters(for ids: [Int64], in db: Database) throws
        -> [Int64: [Double]]
    {
        guard !ids.isEmpty else { return [:] }
        let marks = ids.map { _ in "?" }.joined(separator: ", ")
        return try GRDB.Row.fetchAll(
            db,
            sql: """
                SELECT seriesId, number
                FROM \(BestChapterView.databaseTableName)
                WHERE seriesId IN (\(marks)) AND rank = 1 AND isVisible = 1
                ORDER BY number
                """,
            arguments: StatementArguments(ids)
        )
        .reduce(into: [Int64: [Double]]()) { out, row in
            out[row["seriesId"], default: []].append(row["number"])
        }
    }

    nonisolated private static func size(of url: URL) -> Int64 {
        let fileManager = FileManager.default
        guard
            let enumerator = fileManager.enumerator(
                at: url,
                includingPropertiesForKeys: [.fileAllocatedSizeKey, .isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
        else { return 0 }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard
                let values = try? fileURL.resourceValues(
                    forKeys: [.fileAllocatedSizeKey, .isDirectoryKey]),
                values.isDirectory != true
            else { continue }

            total += Int64(values.fileAllocatedSize ?? 0)
        }
        return total
    }

    fileprivate struct ChapterRow: Decodable, FetchableRecord {
        let chapterPath: String
        let number: Double
        let sourceSlug: String?
        let seriesId: Int64
        let title: String
        let cover: URL?
        let coverPath: String?
        let entrySourceId: Int64?
    }

    fileprivate struct Row: Sendable, Equatable {
        let seriesId: Int64
        let title: String
        let cover: URL?
        let coverPath: String?
        let bytes: Int64
        let chapterCount: Int
        let authors: String?
        let sources: [String]
        let downloaded: [Bool]
        let sourceId: Int64?
    }
}

// MARK: - SeriesStorage

struct SeriesStorage: Identifiable, Sendable, Equatable {
    let id: SeriesRecord.ID
    let title: String
    let cover: URL?
    let bytes: Int64
    let chapterCount: Int
    var authors: String? = nil
    var sources: [String] = []
    var downloaded: [Bool] = []
    var sourceId: Int64? = nil
}
