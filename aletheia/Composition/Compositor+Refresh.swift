//
//  Compositor+Refresh.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import GRDB
import Tagged

extension Compositor {
    actor Refresh {
        private let database: DatabaseClient
        private let log: AppLog
        private var inFlight: [OriginRecord.ID: Task<Outcome, Never>] = [:]

        init(database: DatabaseClient, log: AppLog = .shared) {
            self.database = database
            self.log = log
        }

        enum Outcome: Equatable, Sendable {
            case added(Int)
            case unchanged
            case failed(String)

            var count: Int {
                if case let .added(count) = self { count } else { 0 }
            }
        }

        func chapters(
            source: Source,
            seriesSlug: String,
            originId: OriginRecord.ID
        ) async -> Outcome {
            if let existing = inFlight[originId] {
                return await existing.value
            }

            let task = Task { [weak self] in
                guard let self else { return Outcome.failed("Refresh was cancelled.") }
                let outcome = await self.perform(source: source, seriesSlug: seriesSlug, originId: originId)
                await self.finish(originId)
                return outcome
            }
            inFlight[originId] = task

            return await task.value
        }

        func metadata(source: Source, seriesSlug: String, originId: OriginRecord.ID) async {
            do {
                let detail = try await source.details(seriesSlug: seriesSlug)
                try await database.writer.write { db in
                    try Self.write(detail, for: originId, in: db)
                }
            } catch {
                log.log("origin \(originId.rawValue) metadata refresh failed - \(error)", category: "refresh")
            }
        }

        func cancel(originId: OriginRecord.ID) {
            inFlight[originId]?.cancel()
        }

        func cancelAll() {
            for task in inFlight.values { task.cancel() }
        }

        private func finish(_ originId: OriginRecord.ID) {
            inFlight[originId] = nil
        }

        private func perform(
            source: Source,
            seriesSlug: String,
            originId: OriginRecord.ID
        ) async -> Outcome {
            do {
                let stored = try await database.reader.read { db in
                    try ChapterRecord
                        .filter(ChapterRecord.Columns.originId == originId.rawValue)
                        .fetchCount(db)
                }

                let listing: ChapterRevalidation
                if let revalidating = source as? any RevalidatingSource {
                    listing = try await revalidating.chapters(seriesSlug: seriesSlug, stored: stored)
                } else {
                    listing = .changed(try await source.chapters(seriesSlug: seriesSlug))
                }
                let fetched = Date.now

                let added = try await database.writer.write { db -> Int in
                    var inserted = 0
                    if case let .changed(entries) = listing, !entries.isEmpty {
                        inserted = try Self.upsert(entries, for: originId, in: db)
                    }

                    _ = try OriginRecord
                        .filter(key: originId.rawValue)
                        .updateAll(
                            db,
                            OriginRecord.Columns.chaptersFetchedDate.set(to: fetched),
                            OriginRecord.Columns.fetchAttemptedDate.set(to: fetched),
                            OriginRecord.Columns.fetchError.set(to: nil)
                        )

                    if let origin = try OriginRecord.fetchOne(db, key: originId.rawValue) {
                        try SeriesLanguagePriorityRecord.seedDefaults(for: origin.seriesId, in: db)
                    }

                    return inserted
                }

                log.log(
                    "origin \(originId.rawValue) \(listing.summary), \(added) new, had \(stored)",
                    category: "refresh"
                )

                return added > 0 ? .added(added) : .unchanged
            } catch {
                let failure = Failure(error, fallback: "Couldn't Load Chapters")
                let reason = failure.message.isEmpty ? failure.title : failure.message

                try? await database.writer.write { db in
                    _ = try OriginRecord
                        .filter(key: originId.rawValue)
                        .updateAll(
                            db,
                            OriginRecord.Columns.fetchAttemptedDate.set(to: Date.now),
                            OriginRecord.Columns.fetchError.set(to: reason)
                        )
                }

                log.log("origin \(originId.rawValue) chapter fetch FAILED - \(error)", category: "refresh")
                return .failed(reason)
            }
        }
    }
}

// MARK: - Writes

extension Compositor.Refresh {
    nonisolated fileprivate static func write(
        _ detail: SeriesDetail,
        for originId: OriginRecord.ID,
        in db: Database
    ) throws {
        guard var origin = try OriginRecord.fetchOne(db, key: originId.rawValue) else { return }

        _ = try origin.updateChanges(db) {
            $0.synopsis = detail.synopsis
            $0.classification = detail.classification
            $0.publication = detail.publication
            $0.metadataFetchedDate = .now
        }

        for value in [detail.title] + detail.altTitles {
            _ = try TitleRecord.findOrCreate(
                TitleRecord(id: nil, seriesId: origin.seriesId, originId: originId, value: value),
                in: db
            )
        }

        for url in detail.covers {
            _ = try CoverRecord.findOrCreate(
                CoverRecord(id: nil, seriesId: origin.seriesId, originId: originId, url: url, path: nil),
                in: db
            )
        }
    }

    @discardableResult
    nonisolated fileprivate static func upsert(
        _ entries: [ChapterEntry],
        for originId: OriginRecord.ID,
        in db: Database
    ) throws -> Int {
        guard !entries.isEmpty else { return 0 }
        var inserted = 0

        var scanlators: [String: ScanlatorRecord.ID] = [:]
        for entry in entries where scanlators[entry.scanlator] == nil {
            let scanlator = try ScanlatorRecord.findOrCreate(
                ScanlatorRecord(id: nil, name: entry.scanlator),
                in: db
            )
            guard let scanlatorId = scanlator.id else { continue }
            scanlators[entry.scanlator] = scanlatorId

            var priority = OriginScanlatorPriorityRecord(
                originId: originId,
                scanlatorId: scanlatorId,
                priority: scanlators.count - 1
            )
            try priority.insert(db, onConflict: .ignore)
        }

        let existing = try ChapterRecord
            .filter(ChapterRecord.Columns.originId == originId)
            .fetchAll(db)
        let bySlug = Dictionary(existing.map { ($0.slug, $0) }, uniquingKeysWith: { first, _ in first })

        for entry in entries {
            guard let scanlatorId = scanlators[entry.scanlator] else { continue }

            if var current = bySlug[entry.slug] {
                _ = try current.updateChanges(db) {
                    $0.title = entry.title
                    $0.number = entry.number
                    $0.publishedDate = entry.publishedDate
                    $0.language = entry.language
                    $0.url = entry.url
                }
            } else {
                var chapter = ChapterRecord(
                    id: nil,
                    originId: originId,
                    scanlatorId: scanlatorId,
                    slug: entry.slug,
                    title: entry.title,
                    number: entry.number,
                    publishedDate: entry.publishedDate,
                    language: entry.language,
                    progress: 0,
                    lastReadDate: nil,
                    url: entry.url,
                    path: nil
                )
                try chapter.insert(db)
                inserted += 1
            }
        }

        return inserted
    }
}
