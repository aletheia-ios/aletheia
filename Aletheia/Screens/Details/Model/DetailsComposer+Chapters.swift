//
//  DetailsComposer+Chapters.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/8/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

import struct SwiftUI.ImageResource

extension DetailsComposer {
    @MainActor
    @Observable
    final class Chapters: DetailsApplying, DetailsWriting {
        private(set) var chapters: [Row] = []
        private(set) var showAll = false
        private(set) var numbering: ChapterNumbering = .all
        private(set) var sort: ChapterSort = .numberDescending

        private(set) var saving = false
        private(set) var failure: Failure?

        @ObservationIgnored private var seriesId: SeriesRecord.ID?

        private let database: DatabaseClient

        init(database: DatabaseClient) {
            self.database = database
        }

        func apply(_ stored: Stored) {
            seriesId = stored.series.id

            if chapters != stored.chapters { chapters = stored.chapters }
            if showAll != stored.series.showAllChapters { showAll = stored.series.showAllChapters }
            if numbering != stored.series.numbering { numbering = stored.series.numbering }
            if sort != stored.series.chapterSort { sort = stored.series.chapterSort }
        }

        func clear() {
            failure = nil
        }

        var next: Row? {
            let target = ContinueTarget.pick(
                chapters.map {
                    ContinueTarget.Candidate(
                        chapterId: $0.id, number: $0.number, progress: $0.progress,
                        lastReadDate: $0.lastReadDate, canRead: $0.canRead)
                })
            return target.flatMap { target in chapters.first { $0.id == target.chapterId.rawValue }
            }
        }

        var started: Bool {
            chapters.contains { $0.progress > 0 }
        }

        func read(_ chapter: Row) -> Target? {
            guard let seriesId else { return nil }
            guard chapters.contains(where: { $0.id == chapter.id }) else { return nil }

            return Target(
                seriesId: seriesId,
                chapterId: ChapterRecord.ID(rawValue: chapter.id)
            )
        }

        func open(_ chapter: Row) async {
            guard let seriesId else { return }
            let opened = Date.now

            do {
                try await database.writer.write { db in
                    try ChapterRecord.apply(
                        readDate: opened,
                        toNumbers: [chapter.number],
                        in: seriesId,
                        db: db
                    )

                    try SeriesRecord.markRead(seriesId, at: opened, db: db)
                }
            } catch {
                AppLog.shared.log("chapter open failed - \(error)", category: .details)
                failure = Failure(error, fallback: "Couldn't Open Chapter")
            }
        }

        func request(read: Bool, numbers: [Double]) -> Request? {
            let unique = Set(numbers)
            guard unique.count > 1 else { return nil }

            let touched = chapters.filter { unique.contains($0.number) }
            let losing = touched.filter {
                read ? ($0.progress > 0 && $0.progress < 1) : $0.progress > 0
            }

            return Request(
                read: read,
                numbers: Array(unique),
                scope: unique.count,
                affected: Set(losing.map(\.number)).count
            )
        }

        func mark(read: Bool, numbers: [Double]) async {
            guard let seriesId else { return }
            let numbers = Array(Set(numbers))
            guard !numbers.isEmpty else { return }

            saving = true
            defer { saving = false }

            do {
                #if DEBUG
                    try DemoMode.fault("details-chapters")
                #endif

                try await database.writer.write { db in
                    try ChapterRecord.apply(
                        progress: read ? 1.0 : 0.0,
                        toNumbers: numbers,
                        in: seriesId,
                        monotonic: read,
                        db: db
                    )

                    try SeriesTrackerRecord.enqueue(for: seriesId, in: db)
                }
            } catch {
                AppLog.shared.log("chapter progress update failed - \(error)", category: .details)
                failure = Failure(error, fallback: "Couldn't Update Progress")
            }
        }

        func show(all value: Bool) async {
            await write(SeriesRecord.Columns.showAllChapters, value)
        }

        func set(numbering value: ChapterNumbering) async {
            await write(SeriesRecord.Columns.numbering, value.rawValue)
        }

        func set(sort value: ChapterSort) async {
            await write(SeriesRecord.Columns.chapterSort, value.rawValue)
        }

        private func write(_ column: Column, _ value: some DatabaseValueConvertible) async {
            guard let seriesId else { return }

            saving = true
            defer { saving = false }

            do {
                try await database.writer.write { db in
                    _ =
                        try SeriesRecord
                        .filter(key: seriesId.rawValue)
                        .updateAll(db, column.set(to: value))
                }
            } catch {
                AppLog.shared.log("chapter visibility update failed - \(error)", category: .details)
                failure = Failure(error, fallback: "Couldn't Update Chapter List")
            }
        }
    }
}

extension DetailsComposer.Chapters {
    struct Row: Identifiable, Hashable {
        let id: Int64
        let number: Double
        let title: String
        let scanlator: String
        let language: LanguageCode
        let publishedDate: Date
        let progress: Double
        let url: URL

        let sourceSlug: String?
        let sourceName: String?
        let sourceIcon: URL?
        let canRead: Bool

        let downloaded: Bool
        var lastReadDate: Date? = nil

        var finished: Bool { progress >= 1 }
    }

    struct Target: Hashable, Identifiable {
        let seriesId: SeriesRecord.ID
        let chapterId: ChapterRecord.ID

        var id: Int64 { chapterId.rawValue }
    }

    struct Request: Identifiable {
        let id = UUID()

        let read: Bool
        let numbers: [Double]
        let scope: Int

        let affected: Int
    }
}

extension DetailsComposer.Chapters {
    nonisolated static func rows(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws -> [Chapter] {
        let sql = """
            SELECT
                c.id AS id,
                c.\(ChapterRecord.Columns.slug.name) AS slug,
                c.\(ChapterRecord.Columns.title.name) AS title,
                c.\(ChapterRecord.Columns.number.name) AS number,
                c.\(ChapterRecord.Columns.language.name) AS language,
                c.\(ChapterRecord.Columns.progress.name) AS progress,
                c.\(ChapterRecord.Columns.lastReadDate.name) AS lastReadDate,
                c.\(ChapterRecord.Columns.url.name) AS url,
                c.\(ChapterRecord.Columns.path.name) AS path,
                c.\(ChapterRecord.Columns.publishedDate.name) AS publishedDate,
                s.\(ScanlatorRecord.Columns.name.name) AS scanlator,
                o.\(OriginRecord.Columns.slug.name) AS originSlug,
                src.\(SourceRecord.Columns.slug.name) AS sourceSlug
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(BestChapterView.databaseTableName) bc ON bc.chapterId = c.id
            JOIN \(ScanlatorRecord.databaseTableName) s ON s.id = c.\(ChapterRecord.Columns.scanlatorId.name)
            JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
            LEFT JOIN \(SourceRecord.databaseTableName) src ON src.id = o.\(OriginRecord.Columns.sourceId.name)
            WHERE bc.seriesId = ?
              AND (bc.showAllChapters = 1 OR bc.rank = 1)
              AND bc.isVisible = 1
            ORDER BY bc.number ASC
            """

        return try Chapter.fetchAll(db, sql: sql, arguments: [id])
    }

    struct Chapter: Decodable, FetchableRecord, Sendable {
        let id: Int64
        let slug: String
        let title: String
        let number: Double
        let language: LanguageCode
        let progress: Double
        let lastReadDate: Date?
        let url: URL
        let path: String?
        let publishedDate: Date
        let scanlator: String
        let originSlug: String
        let sourceSlug: String?
    }

    nonisolated static func display(
        _ rows: [Chapter],
        registry: Compositor.Registry
    ) -> [Row] {
        rows.map { row in
            let source = row.sourceSlug.flatMap { registry.source(slug: $0) }

            return Row(
                id: row.id,
                number: row.number,
                title: row.title,
                scanlator: row.scanlator,
                language: row.language,
                publishedDate: row.publishedDate,
                progress: row.progress,
                url: row.url,
                sourceSlug: row.sourceSlug,
                sourceName: source?.descriptor.name,
                sourceIcon: source?.descriptor.icon,
                canRead: source != nil,
                downloaded: row.path != nil,
                lastReadDate: row.lastReadDate
            )
        }
    }
}

extension DetailsComposer.Chapters {
    nonisolated static func slice(above chapter: Row, in sorted: [Row]) -> [Row] {
        guard let index = sorted.firstIndex(where: { $0.id == chapter.id }) else {
            return [chapter]
        }
        return Array(sorted[...index])
    }

    nonisolated static func slice(below chapter: Row, in sorted: [Row]) -> [Row] {
        guard let index = sorted.firstIndex(where: { $0.id == chapter.id }) else {
            return [chapter]
        }
        return Array(sorted[index...])
    }

    nonisolated static func preview(_ sorted: [Row], from id: Int64?, ascending: Bool, limit: Int)
        -> Range<Int>
    {
        guard let id, let index = sorted.firstIndex(where: { $0.id == id }) else {
            return 0..<min(limit, sorted.count)
        }

        let start = min(max(ascending ? index : index + 1 - limit, 0), max(sorted.count - limit, 0))
        return start..<min(start + limit, sorted.count)
    }

    nonisolated static func anchor(_ id: Int64?, in all: [Row], visible: [Row]) -> Int64? {
        guard let id, let current = all.first(where: { $0.id == id }) else { return nil }
        if visible.contains(where: { $0.id == id }) { return id }
        return visible.filter { $0.number >= current.number }.min { $0.number < $1.number }?.id
    }

    nonisolated static func enqueueable(_ rows: [Row]) -> [Row] {
        rows.filter { $0.canRead && !$0.downloaded }
    }

    var unreadToDownload: Int {
        chapters.filter { !$0.finished && !$0.downloaded }.count
    }

    var toDownload: Int {
        chapters.filter { !$0.downloaded }.count
    }

    var downloadedCount: Int {
        chapters.filter(\.downloaded).count
    }

    var readDownloads: [ChapterRecord.ID] {
        chapters.filter { $0.downloaded && $0.finished }.map { ChapterRecord.ID(rawValue: $0.id) }
    }
}
