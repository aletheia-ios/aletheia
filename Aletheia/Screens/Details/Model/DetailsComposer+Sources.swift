//
//  DetailsComposer+Sources.swift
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
    final class Sources: DetailsApplying, DetailsWriting {
        private(set) var origins: [Origin] = []

        private(set) var languageOrder: [Language] = []
        private(set) var scanlatorOrder: [Group] = []
        private(set) var isLoadingLanguages = false
        private(set) var isLoadingScanlators = false

        private(set) var writing: Set<Int64> = []

        var saving: Bool { !writing.isEmpty }
        private(set) var failure: Failure?

        @ObservationIgnored private var seriesId: SeriesRecord.ID?

        private let registry: Compositor.Registry
        private let database: DatabaseClient

        init(registry: Compositor.Registry, database: DatabaseClient) {
            self.registry = registry
            self.database = database
        }

        func apply(_ stored: Stored) {
            seriesId = stored.series.id

            let names = stored.origins.map { $0.sourceName ?? $0.sourceSlug ?? "Unknown Source" }

            let mapped = zip(stored.origins, names).map { row, name in
                let source = row.sourceSlug.flatMap { registry.source(slug: $0) }

                return Origin(
                    id: row.id,
                    name: name,
                    slug: row.slug,
                    marker: OriginMarker.make(slug: row.slug, name: name, among: names),
                    sourceSlug: row.sourceSlug,
                    host: row.sourceBaseURL?.host() ?? row.sourceSlug ?? "",
                    url: URL(string: row.url),
                    icon: source?.descriptor.icon,
                    quotable: source?.descriptor.quotableSlug ?? false,
                    identity: source.map {
                        $0.descriptor.displayedIdentity(list: row.sourceListURL)
                    },
                    fingerprint: source?.descriptor.fingerprint,
                    priority: row.priority,
                    chapterCount: row.chapterCount,
                    fetchedDate: row.chaptersFetchedDate.known,
                    availability: Self.availability(
                        of: row, configured: source?.missingSettings.isEmpty ?? true),
                    failureReason: row.fetchError,
                    failedDate: row.fetchAttemptedDate.known
                )
            }

            if origins != mapped { origins = mapped }
        }

        func clear() {
            failure = nil
        }

        func promote(_ originId: Int64) async {
            let target = OriginRecord.ID(rawValue: originId)

            await arrange([originId]) { ordered in
                guard let index = ordered.firstIndex(of: target) else { return ordered }
                var moved = ordered
                moved.insert(moved.remove(at: index), at: 0)
                return moved
            }
        }

        func reorder(_ ids: [Int64]) async {
            let arranged = ids.map { OriginRecord.ID(rawValue: $0) }

            await arrange(ids) { ordered in
                arranged + ordered.filter { !arranged.contains($0) }
            }
        }

        func remove(_ originId: Int64) async {
            guard let seriesId, origins.count > 1 else { return }
            let target = OriginRecord.ID(rawValue: originId)

            writing.insert(originId)
            defer { writing.remove(originId) }

            do {
                #if DEBUG
                    try DemoMode.fault("details-sources")
                #endif

                try await database.writer.write { db in
                    _ = try OriginRecord.filter(key: target.rawValue).deleteAll(db)
                    try Self.renumber(for: seriesId, in: db)
                }
            } catch {
                failure = Failure(error, fallback: "Couldn't Remove Source")
                AppLog.shared.log(
                    "origin \(originId) remove failed - \(error)", level: .error,
                    category: .details)
            }
        }

        private func arrange(
            _ marked: [Int64],
            _ transform: @escaping ([OriginRecord.ID]) -> [OriginRecord.ID]
        ) async {
            guard let seriesId else { return }

            writing.formUnion(marked)
            defer { writing.subtract(marked) }

            do {
                try await database.writer.write { db in
                    let ordered = try Self.ordered(for: seriesId, in: db)
                    try Self.assign(transform(ordered), in: db)
                }
            } catch {
                failure = Failure(error, fallback: "Couldn't Reorder Sources")
                AppLog.shared.log(
                    "origin reorder failed - \(error)", level: .error, category: .details)
            }
        }

        func languages() async {
            guard let seriesId, !isLoadingLanguages else { return }

            isLoadingLanguages = true
            defer { isLoadingLanguages = false }

            do {
                #if DEBUG
                    try await DemoMode.park("details-languages")
                #endif

                languageOrder = try await database.reader.read { db in
                    try Self.languages(for: seriesId, in: db)
                }
            } catch {
                AppLog.shared.log("languages failed - \(error)", level: .error, category: .details)
            }
        }

        func reorder(languages codes: [String]) async {
            guard let seriesId else { return }

            writing.formUnion(origins.map(\.id))
            defer { writing.subtract(origins.map(\.id)) }

            do {
                try await database.writer.write { db in
                    try SeriesLanguagePriorityRecord.seedDefaults(for: seriesId, in: db)

                    let rows =
                        try SeriesLanguagePriorityRecord
                        .filter(SeriesLanguagePriorityRecord.Columns.seriesId == seriesId)
                        .fetchAll(db)
                    let byLanguage = Dictionary(
                        uniqueKeysWithValues: rows.map { ($0.language, $0) })

                    let ordered = codes.compactMap(LanguageCode.init)
                    let slots = ordered.compactMap { byLanguage[$0]?.priority }.sorted()
                    guard slots.count == ordered.count else { return }

                    for (slot, language) in zip(slots, ordered) {
                        guard var row = byLanguage[language], row.priority != slot else { continue }
                        row.priority = slot
                        try row.update(db)
                    }
                }
                await languages()
            } catch {
                failure = Failure(error, fallback: "Couldn't Reorder Languages")
                AppLog.shared.log(
                    "language reorder failed - \(error)", level: .error, category: .details)
            }
        }

        func scanlators() async {
            guard let seriesId, !isLoadingScanlators else { return }

            isLoadingScanlators = true
            defer { isLoadingScanlators = false }

            do {
                #if DEBUG
                    try await DemoMode.park("details-scanlators")
                #endif

                let rows = try await database.reader.read { db in
                    try Self.scanlators(for: seriesId, in: db)
                }
                scanlatorOrder = Self.group(rows, into: origins)
            } catch {
                AppLog.shared.log(
                    "scanlators failed - \(error)", level: .error, category: .details)
            }
        }

        func reorder(scanlators ids: [Int64], in originId: Int64) async {
            writing.insert(originId)
            defer { writing.remove(originId) }

            do {
                try await database.writer.write { db in
                    for (index, id) in ids.enumerated() {
                        var row = OriginScanlatorPriorityRecord(
                            originId: OriginRecord.ID(rawValue: originId),
                            scanlatorId: ScanlatorRecord.ID(rawValue: id),
                            priority: index
                        )
                        try row.upsert(db)
                    }
                }
                await scanlators()
            } catch {
                failure = Failure(error, fallback: "Couldn't Reorder Scanlators")
                AppLog.shared.log(
                    "scanlator reorder failed - \(error)", level: .error, category: .details)
            }
        }
    }
}

extension DetailsComposer.Sources {
    struct Origin: Identifiable, Hashable {
        let id: Int64
        let name: String
        let slug: String
        let marker: String?
        let sourceSlug: String?
        let host: String
        let url: URL?
        let icon: URL?
        let quotable: Bool
        let identity: String?
        let fingerprint: String?
        let priority: Int
        let chapterCount: Int
        let fetchedDate: Date?
        let availability: Availability
        let failureReason: String?
        let failedDate: Date?

        var label: String { OriginMarker.label(name, marker: marker) }

        var unavailable: Bool { availability != .available }

        var failing: Bool { availability == .failing }

        enum Availability {
            case available, disabled, unconfigured, failing, disconnected
        }
    }

    struct Language: Identifiable, Hashable {
        let id: String
        let flag: String
        let name: String
        let chapterCount: Int
    }

    struct Group: Identifiable, Hashable {
        let id: Int64
        let name: String
        let marker: String?
        let icon: URL?
        var scanlators: [Scanlator]
    }

    struct Scanlator: Identifiable, Hashable {
        let id: Int64
        let name: String
        let chapterCount: Int
    }

    nonisolated static func availability(
        of row: DetailsComposer.Stored.Origin,
        configured: Bool
    ) -> Origin.Availability {
        if row.disconnected || !row.installed {
            .disconnected
        } else if row.disabled {
            .disabled
        } else if !configured {
            .unconfigured
        } else if row.fetchError != nil {
            .failing
        } else {
            .available
        }
    }

    nonisolated static func languages(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws -> [Language] {
        let sql = """
            SELECT
                c.\(ChapterRecord.Columns.language.name) AS code,
                COUNT(c.id) AS chapterCount
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
            LEFT JOIN \(SeriesLanguagePriorityRecord.databaseTableName) slp
                ON slp.\(SeriesLanguagePriorityRecord.Columns.seriesId.name) = o.\(OriginRecord.Columns.seriesId.name)
                AND slp.\(SeriesLanguagePriorityRecord.Columns.language.name) = c.\(ChapterRecord.Columns.language.name)
            WHERE o.\(OriginRecord.Columns.seriesId.name) = ?
            GROUP BY c.\(ChapterRecord.Columns.language.name)
            ORDER BY
                COALESCE(MIN(slp.\(SeriesLanguagePriorityRecord.Columns.priority.name)), 999) ASC,
                c.\(ChapterRecord.Columns.language.name) ASC
            """

        return
            try LanguageRow
            .fetchAll(db, sql: sql, arguments: [id.rawValue])
            .compactMap { row in
                guard let code = LanguageCode(rawValue: row.code) else { return nil }

                return Language(
                    id: code.rawValue,
                    flag: code.flag,
                    name: code.displayName,
                    chapterCount: row.chapterCount
                )
            }
    }

    private struct LanguageRow: Decodable, FetchableRecord, Sendable {
        let code: String
        let chapterCount: Int
    }

    nonisolated static func scanlators(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws -> [ScanlatorRow] {
        let sql = """
            SELECT
                o.id AS originId,
                s.id AS scanlatorId,
                s.\(ScanlatorRecord.Columns.name.name) AS name,
                COUNT(c.id) AS chapterCount
            FROM \(ChapterRecord.databaseTableName) c
            JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
            JOIN \(ScanlatorRecord.databaseTableName) s ON s.id = c.\(ChapterRecord.Columns.scanlatorId.name)
            LEFT JOIN \(OriginScanlatorPriorityRecord.databaseTableName) osp
                ON osp.\(OriginScanlatorPriorityRecord.Columns.originId.name) = o.id
                AND osp.\(OriginScanlatorPriorityRecord.Columns.scanlatorId.name) = s.id
            WHERE o.\(OriginRecord.Columns.seriesId.name) = ?
            GROUP BY o.id, s.id
            ORDER BY
                o.\(OriginRecord.Columns.priority.name) ASC,
                COALESCE(MIN(osp.\(OriginScanlatorPriorityRecord.Columns.priority.name)), 999) ASC,
                s.\(ScanlatorRecord.Columns.name.name) ASC
            """

        return try ScanlatorRow.fetchAll(db, sql: sql, arguments: [id.rawValue])
    }

    struct ScanlatorRow: Decodable, FetchableRecord, Sendable {
        let originId: Int64
        let scanlatorId: Int64
        let name: String
        let chapterCount: Int
    }

    nonisolated static func group(
        _ rows: [ScanlatorRow],
        into origins: [Origin]
    ) -> [Group] {
        var groups: [Group] = []

        for row in rows {
            let scanlator = Scanlator(
                id: row.scanlatorId,
                name: row.name,
                chapterCount: row.chapterCount
            )

            if let index = groups.firstIndex(where: { $0.id == row.originId }) {
                groups[index].scanlators.append(scanlator)
            } else {
                let origin = origins.first { $0.id == row.originId }

                groups.append(
                    Group(
                        id: row.originId,
                        name: origin?.name ?? "Unknown Source",
                        marker: origin?.marker,
                        icon: origin?.icon,
                        scanlators: [scanlator]
                    )
                )
            }
        }

        return groups
    }

    nonisolated static func ordered(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws -> [OriginRecord.ID] {
        try OriginRecord
            .select(OriginRecord.Columns.id, as: OriginRecord.ID.self)
            .filter(OriginRecord.Columns.seriesId == id)
            .order(OriginRecord.Columns.priority.asc, OriginRecord.Columns.id.asc)
            .fetchAll(db)
    }

    nonisolated static func assign(
        _ ordered: [OriginRecord.ID],
        in db: Database
    ) throws {
        for (position, id) in ordered.enumerated() {
            _ =
                try OriginRecord
                .filter(key: id.rawValue)
                .updateAll(db, OriginRecord.Columns.priority.set(to: position))
        }
    }

    nonisolated static func renumber(
        for id: SeriesRecord.ID,
        in db: Database
    ) throws {
        try assign(try ordered(for: id, in: db), in: db)
    }
}
