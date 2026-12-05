//
//  DetailsComposer+Split.swift
//  Aletheia
//
//  Created by Angelo Carasig on 3/10/2026.
//

import Foundation
import GRDB
import Tagged

extension DetailsComposer {
    struct Split: Sendable {
        let originId: OriginRecord.ID
        let sourceSlug: String?
        let detail: SeriesDetail?
        let others: [Supply]
        let unchecked: [String]
    }

    func prepareSplit(_ originId: Int64) async throws -> Split.Preview {
        guard let seriesId,
            let target = sources.origins.first(where: { $0.id == originId })
        else { throw RecordError.missingIdentifier }

        #if DEBUG
            try await DemoMode.park("details-split")
            try DemoMode.fault("details-split-prepare")
        #endif

        let rest = sources.origins.filter { $0.id != originId }
        let askable = rest.filter { $0.availability == .available || $0.failing }
        let opener = target.sourceSlug.flatMap { registry.source(slug: $0) }
        let links = tracking.links
        let tracking = tracking

        async let detail: SeriesDetail? = {
            guard let opener else { return nil }
            return try? await opener.details(seriesSlug: target.slug)
        }()

        let answers = await withTaskGroup(of: Split.Answer.self) { group in
            for (order, origin) in rest.enumerated() where askable.contains(origin) {
                let source = origin.sourceSlug.flatMap { registry.source(slug: $0) }
                group.addTask {
                    let detail = try? await source?.details(seriesSlug: origin.slug)
                    return Split.Answer(
                        order: order,
                        name: origin.label,
                        supply: detail.map {
                            Split.Supply(
                                owner: .origin(OriginRecord.ID(rawValue: origin.id)),
                                titles: [$0.title] + $0.altTitles,
                                covers: $0.covers,
                                tags: $0.tags,
                                authors: $0.authors
                            )
                        }
                    )
                }
            }

            for (offset, link) in links.enumerated() {
                group.addTask {
                    let entry = try? await tracking.entry(link.tracker, remoteId: link.remoteId)
                    return Split.Answer(
                        order: rest.count + offset,
                        name: link.tracker.name,
                        supply: entry.map {
                            Split.Supply(
                                owner: .tracker(SeriesTrackerRecord.ID(rawValue: link.id)),
                                titles: $0.titles,
                                covers: $0.covers,
                                tags: $0.tags,
                                authors: []
                            )
                        }
                    )
                }
            }

            return await group.reduce(into: []) { $0.append($1) }.sorted { $0.order < $1.order }
        }

        let skipped = rest.filter { !askable.contains($0) }.map(\.label)
        let silent = answers.filter { $0.supply == nil }.map(\.name)

        let split = Split(
            originId: OriginRecord.ID(rawValue: originId),
            sourceSlug: target.sourceSlug,
            detail: await detail,
            others: answers.compactMap(\.supply),
            unchecked: skipped + silent
        )

        let diff = try await database.reader.read { db in
            try Split.diff(split, from: seriesId, in: db)
        }

        var movingTags = diff.tags.map(\.displayName)

        #if DEBUG
            movingTags = DemoMode.visibleTags(movingTags)
        #endif

        return Split.Preview(
            split: split,
            name: target.label,
            title: split.detail?.title ?? diff.movingTitles.first?.value ?? target.name,
            cover: split.detail?.covers.first ?? diff.movingCovers.first?.url,
            chapters: diff.chapters,
            furthest: diff.furthest,
            leaving: diff.movingTitles.map(\.value),
            shared: diff.sharedTitles.map { $0.0.value },
            tags: movingTags
        )
    }

    func split(_ split: Split) async throws {
        guard let seriesId else { return }

        do {
            #if DEBUG
                try DemoMode.fault("details-split")
            #endif

            let id = try await database.writer.write { db in
                try Split.commit(split, from: seriesId, in: db)
            }
            AppLog.shared.log(
                "split origin \(split.originId.rawValue) out of series \(seriesId.rawValue) into \(id.rawValue)",
                category: .details)

            observe(id)
            assets.enqueue(series: id)
        } catch {
            AppLog.shared.log(
                "split of origin \(split.originId.rawValue) failed - \(error)", level: .error,
                category: .details)
            throw error
        }
    }
}

extension DetailsComposer.Split {
    struct Answer: Sendable {
        let order: Int
        let name: String
        let supply: Supply?
    }

    struct Supply: Sendable {
        let owner: Owner
        let titles: [String]
        let covers: [URL]
        let tags: [String]
        let authors: [String]
    }

    enum Owner: Sendable, Hashable {
        case origin(OriginRecord.ID)
        case tracker(SeriesTrackerRecord.ID)
    }

    struct Diff: Sendable {
        var metadataId: MetadataRecord.ID?
        var movingTitles: [TitleRecord] = []
        var sharedTitles: [(TitleRecord, MetadataRecord.ID?)] = []
        var movingCovers: [CoverRecord] = []
        var sharedCovers: [(CoverRecord, MetadataRecord.ID?)] = []
        var tags: [TagRecord] = []
        var authors: [AuthorRecord] = []
        var chapters = 0
        var furthest: Double?
    }

    struct Preview: Sendable {
        let split: DetailsComposer.Split
        let name: String
        let title: String
        let cover: URL?
        let chapters: Int
        let furthest: Double?
        let leaving: [String]
        let shared: [String]
        let tags: [String]
    }

    nonisolated static func key(_ title: String) -> String {
        title.localizedLowercase
    }

    nonisolated static func diff(
        _ split: Self,
        from seriesId: SeriesRecord.ID,
        in db: Database
    ) throws -> Diff {
        var diff = Diff()

        let suppliers =
            try MetadataRecord
            .filter(MetadataRecord.Columns.seriesId == seriesId)
            .fetchAll(db)

        diff.metadataId = suppliers.first { $0.originId == split.originId }?.id

        func supplier(of owner: Owner) -> MetadataRecord.ID? {
            suppliers.first {
                switch owner {
                case .origin(let id): $0.originId == id
                case .tracker(let id): $0.trackerId == id
                }
            }?.id
        }

        var titles: [String: MetadataRecord.ID?] = [:]
        var covers: [URL: MetadataRecord.ID?] = [:]
        var tags: Set<String> = []
        var authors: Set<String> = []

        for supply in split.others {
            let owner = supplier(of: supply.owner)
            for value in supply.titles where titles.index(forKey: key(value)) == nil {
                titles.updateValue(owner, forKey: key(value))
            }
            for url in supply.covers where covers.index(forKey: url) == nil {
                covers.updateValue(owner, forKey: url)
            }
            tags.formUnion(supply.tags.map(TagRecord.normalised))
            authors.formUnion(supply.authors)
        }

        if let metadataId = diff.metadataId {
            let attributedTitles =
                try TitleRecord
                .filter(TitleRecord.Columns.seriesId == seriesId)
                .filter(TitleRecord.Columns.metadataId == metadataId)
                .order(TitleRecord.Columns.id)
                .fetchAll(db)

            for title in attributedTitles {
                if let owner = titles[key(title.value)] {
                    diff.sharedTitles.append((title, owner))
                } else {
                    diff.movingTitles.append(title)
                }
            }

            let total =
                try TitleRecord
                .filter(TitleRecord.Columns.seriesId == seriesId)
                .fetchCount(db)
            if !diff.movingTitles.isEmpty, diff.movingTitles.count == total {
                diff.sharedTitles.append((diff.movingTitles.removeFirst(), nil))
            }

            let attributedCovers =
                try CoverRecord
                .filter(CoverRecord.Columns.seriesId == seriesId)
                .filter(CoverRecord.Columns.metadataId == metadataId)
                .order(CoverRecord.Columns.id)
                .fetchAll(db)

            for cover in attributedCovers {
                if let owner = covers[cover.url] {
                    diff.sharedCovers.append((cover, owner))
                } else {
                    diff.movingCovers.append(cover)
                }
            }
        }

        if let detail = split.detail, split.unchecked.isEmpty {
            let leavingTags = Set(detail.tags.map(TagRecord.normalised)).subtracting(tags)
            diff.tags = try TagRecord.fetchAll(
                db,
                sql: """
                    SELECT t.*
                    FROM \(TagRecord.databaseTableName) t
                    JOIN \(SeriesTagRecord.databaseTableName) st
                      ON st.\(SeriesTagRecord.Columns.tagId.name) = t.id
                    WHERE st.\(SeriesTagRecord.Columns.seriesId.name) = ?
                    ORDER BY t.id
                    """,
                arguments: [seriesId]
            ).filter { leavingTags.contains($0.normalizedName) }

            let leavingAuthors = Set(detail.authors).subtracting(authors)
            diff.authors = try AuthorRecord.fetchAll(
                db,
                sql: """
                    SELECT a.*
                    FROM \(AuthorRecord.databaseTableName) a
                    JOIN \(SeriesAuthorRecord.databaseTableName) sa
                      ON sa.\(SeriesAuthorRecord.Columns.authorId.name) = a.id
                    WHERE sa.\(SeriesAuthorRecord.Columns.seriesId.name) = ?
                    ORDER BY a.id
                    """,
                arguments: [seriesId]
            ).filter { leavingAuthors.contains($0.name) }
        }

        diff.chapters =
            try ChapterRecord
            .filter(ChapterRecord.Columns.originId == split.originId)
            .fetchCount(db)

        diff.furthest = try Double.fetchOne(
            db,
            sql: """
                SELECT MAX(c.\(ChapterRecord.Columns.number.name))
                FROM \(ChapterRecord.databaseTableName) c
                JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
                WHERE o.\(OriginRecord.Columns.seriesId.name) = ?
                  AND c.\(ChapterRecord.Columns.progress.name) >= 1
                """,
            arguments: [seriesId]
        )

        return diff
    }

    @discardableResult
    nonisolated static func commit(
        _ split: Self,
        from seriesId: SeriesRecord.ID,
        in db: Database
    ) throws -> SeriesRecord.ID {
        let diff = try diff(split, from: seriesId, in: db)

        var series = SeriesRecord()
        series.inLibrary = true
        series.addedDate = .now
        if diff.furthest != nil {
            series.status = .reading
            series.lastReadDate =
                try SeriesRecord.fetchOne(db, key: seriesId.rawValue)?.lastReadDate
                ?? .distantPast
        }
        try series.insert(db)
        guard let id = series.id else { throw RecordError.missingIdentifier }

        try SeriesLanguagePriorityRecord.seedDefaults(for: id, in: db)

        try db.execute(
            sql: """
                UPDATE \(OriginRecord.databaseTableName)
                SET \(OriginRecord.Columns.seriesId.name) = ?, \(OriginRecord.Columns.priority.name) = 0
                WHERE id = ?
                """,
            arguments: [id, split.originId]
        )

        if let metadataId = diff.metadataId {
            try db.execute(
                sql: """
                    UPDATE \(MetadataRecord.databaseTableName)
                    SET \(MetadataRecord.Columns.seriesId.name) = ?
                    WHERE id = ?
                    """,
                arguments: [id, metadataId]
            )

            _ =
                try TitleRecord
                .filter(diff.movingTitles.compactMap(\.id).contains(TitleRecord.Columns.id))
                .updateAll(db, TitleRecord.Columns.seriesId.set(to: id))

            for (title, owner) in diff.sharedTitles {
                guard let titleId = title.id else { continue }
                _ =
                    try TitleRecord
                    .filter(key: titleId.rawValue)
                    .updateAll(db, TitleRecord.Columns.metadataId.set(to: owner))
                _ = try TitleRecord.findOrCreate(
                    TitleRecord(id: nil, seriesId: id, metadataId: metadataId, value: title.value),
                    in: db
                )
            }

            _ =
                try CoverRecord
                .filter(diff.movingCovers.compactMap(\.id).contains(CoverRecord.Columns.id))
                .updateAll(db, CoverRecord.Columns.seriesId.set(to: id))

            for (cover, owner) in diff.sharedCovers {
                guard let coverId = cover.id else { continue }
                _ =
                    try CoverRecord
                    .filter(key: coverId.rawValue)
                    .updateAll(db, CoverRecord.Columns.metadataId.set(to: owner))
                _ = try CoverRecord.findOrCreate(
                    CoverRecord(
                        id: nil, seriesId: id, metadataId: metadataId, url: cover.url, path: nil),
                    in: db
                )
            }
        }

        _ =
            try SeriesTagRecord
            .filter(SeriesTagRecord.Columns.seriesId == seriesId)
            .filter(diff.tags.compactMap(\.id).contains(SeriesTagRecord.Columns.tagId))
            .deleteAll(db)

        _ =
            try SeriesAuthorRecord
            .filter(SeriesAuthorRecord.Columns.seriesId == seriesId)
            .filter(diff.authors.compactMap(\.id).contains(SeriesAuthorRecord.Columns.authorId))
            .deleteAll(db)

        if let detail = split.detail, let source = split.sourceSlug {
            _ = try OriginRefresher.write(detail, for: split.originId, source: source, in: db)
        }

        let titled =
            try TitleRecord
            .filter(TitleRecord.Columns.seriesId == id)
            .fetchCount(db) > 0
        if !titled, let fallback = try fallbackTitle(for: seriesId, in: db) {
            _ = try TitleRecord.findOrCreate(
                TitleRecord(id: nil, seriesId: id, metadataId: nil, value: fallback), in: db)
        }

        try pin(id, preferring: split.detail, in: db)
        try unpin(seriesId, in: db)
        try DetailsComposer.Sources.renumber(for: seriesId, in: db)

        if let furthest = diff.furthest {
            let numbers = try Double.fetchAll(
                db,
                sql: """
                    SELECT DISTINCT \(ChapterRecord.Columns.number.name)
                    FROM \(ChapterRecord.databaseTableName)
                    WHERE \(ChapterRecord.Columns.originId.name) = ?
                      AND \(ChapterRecord.Columns.number.name) <= ?
                    """,
                arguments: [split.originId, furthest]
            )
            try ChapterRecord.apply(progress: 1.0, toNumbers: numbers, in: id, db: db)
        }

        try CollectionRules.reconcile(series: id, in: db)
        try SeriesFTS5View.reindex([seriesId, id], in: db)
        try SeriesEventRecord.record(.split, for: id, related: seriesId, in: db)

        return id
    }

    nonisolated static func fallbackTitle(for id: SeriesRecord.ID, in db: Database) throws
        -> String?
    {
        let pinned = try SeriesRecord.fetchOne(db, key: id.rawValue)?.preferredTitleId
        let title =
            try pinned.flatMap { try TitleRecord.fetchOne(db, key: $0.rawValue) }
            ?? TitleRecord
            .filter(TitleRecord.Columns.seriesId == id)
            .order(TitleRecord.Columns.id)
            .fetchOne(db)
        return title?.value
    }

    nonisolated static func pin(
        _ id: SeriesRecord.ID,
        preferring detail: SeriesDetail?,
        in db: Database
    ) throws {
        let metadataId =
            try MetadataRecord
            .filter(MetadataRecord.Columns.seriesId == id)
            .select(MetadataRecord.Columns.id, as: MetadataRecord.ID.self)
            .fetchOne(db)

        let titles =
            try TitleRecord
            .filter(TitleRecord.Columns.seriesId == id)
            .order(TitleRecord.Columns.id)
            .fetchAll(db)
        let wanted = detail.map { key($0.title) }
        let title = titles.first { key($0.value) == wanted } ?? titles.first

        let covers =
            try CoverRecord
            .filter(CoverRecord.Columns.seriesId == id)
            .order(CoverRecord.Columns.id)
            .fetchAll(db)
        let cover = covers.first { $0.url == detail?.covers.first } ?? covers.first

        _ =
            try SeriesRecord
            .filter(key: id.rawValue)
            .updateAll(
                db,
                SeriesRecord.Columns.preferredTitleId.set(to: title?.id),
                SeriesRecord.Columns.preferredCoverId.set(to: cover?.id),
                SeriesRecord.Columns.preferredSynopsisId.set(to: metadataId),
                SeriesRecord.Columns.preferredClassificationId.set(to: metadataId),
                SeriesRecord.Columns.preferredPublicationId.set(to: metadataId)
            )
    }

    nonisolated static func unpin(_ id: SeriesRecord.ID, in db: Database) throws {
        let series = SeriesRecord.databaseTableName

        func kept(_ column: Column, in table: String) -> String {
            """
            \(column.name) = (
                SELECT k.id FROM \(table) k
                WHERE k.id = \(series).\(column.name) AND k.seriesId = \(series).id
            )
            """
        }

        try db.execute(
            sql: """
                UPDATE \(series) SET
                    \(kept(SeriesRecord.Columns.preferredTitleId, in: TitleRecord.databaseTableName)),
                    \(kept(SeriesRecord.Columns.preferredCoverId, in: CoverRecord.databaseTableName)),
                    \(kept(SeriesRecord.Columns.preferredSynopsisId, in: MetadataRecord.databaseTableName)),
                    \(kept(SeriesRecord.Columns.preferredClassificationId, in: MetadataRecord.databaseTableName)),
                    \(kept(SeriesRecord.Columns.preferredPublicationId, in: MetadataRecord.databaseTableName))
                WHERE id = ?
                """,
            arguments: [id]
        )
    }
}
