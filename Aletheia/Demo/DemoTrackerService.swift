//
//  DemoTrackerService.swift
//  Aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

#if DEBUG
    import Foundation
    import GRDB

    struct DemoTrackerService: BulkListingTracker {
        let tracker: Tracker
        let database: DatabaseClient

        static let username = "mirae"
        static let unclaimed = TrackerCandidate(id: 990_001, title: "Orphaned Heart")

        static let catalogue: [TrackerEntry] = [
            TrackerEntry(
                remoteId: 990_101, title: "Isshiki Wants to Know Love", totalChapters: 64,
                year: 2023,
                authors: "Aoi Hoshino", synopsis: "A quiet student sets out to learn what love is.",
                format: "Manga", publication: .Ongoing),
            TrackerEntry(
                remoteId: 990_102, title: "Isshiki Wants to Know Love, Side Stories",
                totalChapters: 12,
                year: 2024, authors: "Aoi Hoshino", format: "One-shot", publication: .Completed),
            TrackerEntry(
                remoteId: 990_103, title: "Isshiki Wants to Know Love (Novel)", totalChapters: 8,
                year: 2024,
                authors: "Aoi Hoshino", format: "Light Novel", publication: .Completed),
        ]

        func viewer(token: String) async throws -> TrackerViewer {
            TrackerViewer(name: Self.username, stats: TrackerStats(try await list(token: token)))
        }

        func search(_ query: String, adult: Bool, token: String) async throws -> [TrackerCandidate]
        {
            var found = try await entries().filter { $0.title.localizedStandardContains(query) }
                .map(\.candidate)

            if DemoMode.holds("details-unclaimed"),
                Self.unclaimed.title.localizedStandardContains(query)
            {
                found.append(Self.unclaimed)
            }

            if DemoMode.holds("details-tracker-candidates") {
                found =
                    Self.catalogue.map(\.candidate)
                    + (try await entries().prefix(1).map(\.candidate))
            }

            return found
        }

        func entry(remoteId: Int64, token: String) async throws -> TrackerEntry {
            try await entries().first { $0.remoteId == remoteId }
                ?? Self.catalogue.first { $0.remoteId == remoteId }
                ?? TrackerEntry(remoteId: remoteId, title: "")
        }

        func save(_ update: TrackerUpdate, token: String) async throws -> TrackerEntry {
            var entry = try await entry(remoteId: update.remoteId, token: token)
            entry.entryId = update.entryId ?? entry.entryId ?? update.remoteId
            if let progress = update.progress { entry.progress = progress }
            if let status = update.status { entry.status = status }
            if let score = update.score { entry.score = score }
            return entry
        }

        func delete(_ entry: TrackerEntry, token: String) async throws {}

        func list(token: String) async throws -> [TrackerListEntry] {
            if DemoMode.holds("settings-tracker-empty") { return [] }

            return try await entries().filter(\.isListed).map {
                TrackerListEntry(
                    remoteId: $0.remoteId, title: $0.title, cover: $0.cover,
                    totalChapters: $0.totalChapters, progress: $0.progress,
                    status: $0.status?.raw(for: tracker), score: $0.score)
            }
        }

        private func entries() async throws -> [TrackerEntry] {
            try await database.reader.read { db in
                let links =
                    try SeriesTrackerRecord
                    .filter(SeriesTrackerRecord.Columns.tracker == tracker.rawValue)
                    .fetchAll(db)
                let linkIds = links.compactMap(\.id)
                let metadata =
                    try MetadataRecord
                    .filter(linkIds.contains(MetadataRecord.Columns.trackerId))
                    .fetchAll(db)
                let covers =
                    try CoverRecord
                    .filter(metadata.compactMap(\.id).contains(CoverRecord.Columns.metadataId))
                    .order(CoverRecord.Columns.id)
                    .fetchAll(db)
                let coverByMetadata = Dictionary(
                    covers.compactMap { cover in cover.metadataId.map { ($0, cover.url) } },
                    uniquingKeysWith: { first, _ in first })
                let series = try SeriesRecord.fetchAll(db, keys: links.map(\.seriesId))
                let seriesCovers = try CoverRecord.fetchAll(
                    db, keys: series.compactMap(\.preferredCoverId))
                let coverBySeries = Dictionary(
                    uniqueKeysWithValues: series.compactMap { row in
                        seriesCovers.first { $0.id == row.preferredCoverId }.flatMap { cover in
                            row.id.map { ($0, cover.url) }
                        }
                    })
                let metadataByLink = Dictionary(
                    metadata.compactMap { row in row.trackerId.map { ($0, row) } },
                    uniquingKeysWith: { first, _ in first })

                return links.map { link in
                    let row = link.id.flatMap { metadataByLink[$0] }
                    return TrackerEntry(
                        remoteId: link.remoteId,
                        title: link.remoteTitle,
                        totalChapters: link.totalChapters,
                        cover: row?.id.flatMap { coverByMetadata[$0] }
                            ?? coverBySeries[link.seriesId],
                        synopsis: row?.synopsis,
                        publication: row?.publication ?? .Unknown,
                        classification: row?.classification ?? .Unknown,
                        entryId: link.remoteEntryId ?? link.remoteId,
                        status: link.remoteStatus,
                        progress: link.remoteProgress,
                        score: link.remoteScore)
                }
            }
        }
    }
#endif
