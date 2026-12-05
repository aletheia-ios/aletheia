//
//  LibraryBackupRestorer.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation
import GRDB
import Tagged

enum LibraryBackupRestorer {
    struct Summary: Equatable {
        var restoredCount = 0
        var disconnectedCount = 0
        var failures: [Failure] = []

        var missingSources: [LibraryBackup.SourceEntry] = []

        struct Failure: Equatable {
            let title: String
            let reason: String
        }
    }

    static func restore(
        _ backup: LibraryBackup,
        database: DatabaseClient,
        registry: Compositor.Registry,
        persistence: Compositor.Persistence,
        log: AppLog = .shared,
        onProgress: @MainActor (Int, Int) -> Void = { _, _ in }
    ) async -> Summary {
        var summary = Summary()
        let failures = AppLog.Failures()
        log.log("backup restore started - \(backup.series.count) series", category: .backup)
        defer {
            failures.finish(category: .backup, log: log)
            log.log(
                "backup restore finished - \(summary.restoredCount) restored, \(summary.disconnectedCount) disconnected, \(failures.count) failed",
                category: .backup)
        }

        do {
            try await persistence.wipe()
        } catch {
            failures.record(
                "backup restore couldn't wipe the database - \(error)", level: .error,
                category: .backup, log: log)
            return summary
        }

        let collectionSettingsByName = Dictionary(
            uniqueKeysWithValues: backup.collectionSettings.map {
                ($0.name.lowercased(), $0)
            }
        )

        let slugs = await seedSources(
            backup.sources, registry: registry, database: database,
            summary: &summary, log: log, failures: failures)
        let known = Set(slugs.values)
        let series = resolvingSourceSlugs(backup.series, slugs)

        for (index, entry) in series.enumerated() {
            await onProgress(index, backup.series.count)

            let connected = entry.origins.filter { !$0.sourceSlug.isEmpty }
            guard
                let primary = (connected.isEmpty ? entry.origins : connected)
                    .min(by: { $0.priority < $1.priority })
            else { continue }

            if known.contains(primary.sourceSlug) {
                await attach(
                    entry, primary, collectionSettings: collectionSettingsByName,
                    database: database, summary: &summary, log: log, failures: failures)
            } else {
                await attachDisconnected(
                    entry, primary, collectionSettings: collectionSettingsByName,
                    database: database, summary: &summary, log: log, failures: failures)
            }
        }

        do {
            try await database.writer.write { db in
                try attachCollections(
                    backup.collectionSettings.map(\.name), settings: collectionSettingsByName,
                    to: nil, in: db)
            }
        } catch {
            failures.record(
                "backup restore couldn't recreate empty collections - \(error)", level: .error,
                category: .backup, log: log)
        }

        return summary
    }

    private static func seedSources(
        _ sources: [LibraryBackup.SourceEntry],
        registry: Compositor.Registry,
        database: DatabaseClient,
        summary: inout Summary,
        log: AppLog,
        failures: AppLog.Failures
    ) async -> [String: String] {
        guard !sources.isEmpty else {
            log.log(
                "backup restore seeded no sources - the backup names none",
                level: .warning, category: .backup)
            return [:]
        }

        var seeded: [String: String] = [:]
        var missing: [LibraryBackup.SourceEntry] = []

        for source in sources {
            let installed = registry.source(slug: source.slug) != nil
            if !installed { missing.append(source) }

            guard let baseURL = URL(string: source.baseURL),
                let referer = URL(string: source.referer)
            else {
                failures.record(
                    "backup restore skipped source '\(source.slug)' - unusable urls",
                    level: .warning, category: .backup, log: log)
                continue
            }

            let isMihon = source.hasEcosystem && source.ecosystem == SourceEcosystemID.mihon
            if isMihon && !source.hasExternalID {
                failures.record(
                    "backup restore skipped source '\(source.slug)' - mihon source has no external id",
                    level: .warning, category: .backup, log: log)
                continue
            }

            let listURL = source.listURL.isEmpty ? nil : URL(string: source.listURL)
            let record: SourceRecord
            if isMihon {
                record = SourceRecord(
                    mihon: source.externalID,
                    name: source.name,
                    baseURL: baseURL,
                    referer: referer,
                    version: source.version,
                    adult: source.adult,
                    listURL: listURL,
                    installed: installed
                )
            } else {
                record = SourceRecord(
                    slug: source.slug,
                    name: source.name,
                    hash: "",
                    baseURL: baseURL,
                    referer: referer,
                    version: source.version,
                    adult: source.adult,
                    listURL: listURL,
                    installed: installed
                )
            }

            do {
                try await database.writer.write { db in
                    guard
                        try SourceRecord
                            .filter(SourceRecord.Columns.slug == record.slug).fetchOne(db) == nil
                    else { return }

                    var new = record
                    try new.insert(db)
                }
                seeded[source.slug] = record.slug
            } catch {
                failures.record(
                    "backup restore couldn't seed source '\(source.slug)' - \(error)",
                    level: .error, category: .backup, log: log)
            }
        }

        await seedClaims(sources, database: database, log: log, failures: failures)

        log.log(
            "backup restore seeded \(seeded.count) of \(sources.count) source(s), \(missing.count) not installed",
            category: .backup)

        #if DEBUG
            if DemoMode.holds("backup-ghost") || DemoMode.holds("backup-ghost-installed") {
                var ghost = LibraryBackup.SourceEntry()
                let installed = DemoMode.holds("backup-ghost-installed")
                ghost.slug = installed ? "moe.aletheia.mangadex" : "moe.aletheia.ghost"
                ghost.name = installed ? "MangaDex" : "Ghost Reader"
                ghost.version = "1.0.0"
                ghost.listURL = installed ? "" : "https://sources.aletheia.moe/main/index.json"
                missing.append(ghost)
            }
        #endif

        summary.missingSources = missing
        return seeded
    }

    private static func seedClaims(
        _ sources: [LibraryBackup.SourceEntry],
        database: DatabaseClient,
        log: AppLog,
        failures: AppLog.Failures
    ) async {
        for source in sources where !source.replacedBy.isEmpty {
            do {
                try await database.writer.write { db in
                    let present =
                        try SourceRecord
                        .filter(
                            [source.slug, source.replacedBy].contains(SourceRecord.Columns.slug)
                        )
                        .fetchCount(db)
                    guard present == 2 else { return }

                    let existing =
                        try SourceClaimRecord
                        .filter(SourceClaimRecord.Columns.slug == source.slug)
                        .filter(SourceClaimRecord.Columns.claimantSlug == source.replacedBy)
                        .fetchCount(db)
                    guard existing == 0 else { return }

                    var claim = SourceClaimRecord(
                        slug: source.slug, claimantSlug: source.replacedBy)
                    try claim.insert(db)
                }
            } catch {
                failures.record(
                    "backup restore couldn't record '\(source.slug)' -> '\(source.replacedBy)' - \(error)",
                    level: .warning, category: .backup, log: log)
            }
        }
    }

    // MARK: - Source still installed

    private static func attach(
        _ entry: LibraryBackup.SeriesEntry,
        _ primary: LibraryBackup.SeriesEntry.OriginEntry,
        collectionSettings: [String: LibraryBackup.CollectionSettings],
        database: DatabaseClient,
        summary: inout Summary,
        log: AppLog,
        failures: AppLog.Failures
    ) async {
        do {
            #if DEBUG
                if entry.preferredTitle == "Potion Witch" { try DemoMode.fault("backup-series") }
            #endif

            let detail = seriesDetail(entry, primary)

            try await database.writer.write { db in
                guard
                    let sourceId =
                        try SourceRecord
                        .select(SourceRecord.Columns.id, as: SourceRecord.ID.self)
                        .filter(SourceRecord.Columns.slug == primary.sourceSlug)
                        .fetchOne(db)
                else { throw RecordError.missingIdentifier }

                let known =
                    try OriginRecord
                    .filter(OriginRecord.Columns.sourceId == sourceId)
                    .filter([detail.slug, primary.seriesSlug].contains(OriginRecord.Columns.slug))
                    .fetchOne(db)

                let ids: (SeriesRecord.ID, OriginRecord.ID)
                if let known, let originId = known.id {
                    ids = (known.seriesId, originId)
                } else {
                    ids = try DetailsComposer.write(
                        detail, sourceId: sourceId, matching: nil, into: nil, in: db)
                }

                try writeSeriesState(entry, for: ids.0, in: db)
                try applyPreferredTitle(entry.preferredTitle, to: ids.0, in: db)

                let (seriesId, originId) = ids
                try seedChapters(primary.chapters, for: originId, in: db)
                try seedScanlatorPriorities(primary.scanlatorPriorities, for: originId, in: db)
                try seedSecondaryOrigins(entry, primary: primary, to: seriesId, in: db)
                try attachTags(entry.tags, to: seriesId, in: db)
                try attachAuthors(entry.authors, to: seriesId, in: db)
                try attachCollections(
                    entry.collections, settings: collectionSettings, to: seriesId, in: db)
                try writeTrackerLinks(entry.trackerLinks, to: seriesId, in: db)
                try writeHistory(entry, to: seriesId, in: db)
                try touchUpdatedDate(for: seriesId, in: db)
            }

            summary.restoredCount += 1
        } catch {
            failures.record(
                "backup restore failed for '\(entry.preferredTitle)' - \(error)", level: .error,
                category: .backup, log: log)
            summary.failures.append(
                Summary.Failure(
                    title: entry.preferredTitle,
                    reason: Failure(error, fallback: "Couldn't restore this series").sentence))
        }
    }

    // MARK: - Source not installed

    private static func attachDisconnected(
        _ entry: LibraryBackup.SeriesEntry,
        _ primary: LibraryBackup.SeriesEntry.OriginEntry,
        collectionSettings: [String: LibraryBackup.CollectionSettings],
        database: DatabaseClient,
        summary: inout Summary,
        log: AppLog,
        failures: AppLog.Failures
    ) async {
        do {
            try await database.writer.write { db in
                let known =
                    try OriginRecord
                    .filter(OriginRecord.Columns.sourceId == nil)
                    .filter(OriginRecord.Columns.slug == primary.seriesSlug)
                    .fetchOne(db)

                let seriesId: SeriesRecord.ID
                let originId: OriginRecord.ID

                if let known, let knownOriginId = known.id {
                    (seriesId, originId) = (known.seriesId, knownOriginId)
                } else {
                    var series = SeriesRecord()
                    try series.insert(db)
                    guard let newSeriesId = series.id else { throw RecordError.missingIdentifier }
                    try SeriesLanguagePriorityRecord.seedDefaults(for: newSeriesId, in: db)

                    var origin = OriginRecord(
                        seriesId: newSeriesId,
                        sourceId: nil,
                        slug: primary.seriesSlug,
                        url: "",
                        priority: 0
                    )
                    try origin.insert(db)
                    guard let newOriginId = origin.id else { throw RecordError.missingIdentifier }

                    try applyPreferredTitle(entry.preferredTitle, to: newSeriesId, in: db)

                    (seriesId, originId) = (newSeriesId, newOriginId)
                }

                try writeSeriesState(entry, for: seriesId, in: db)
                try seedChapters(primary.chapters, for: originId, in: db)
                try seedScanlatorPriorities(primary.scanlatorPriorities, for: originId, in: db)
                try seedSecondaryOrigins(entry, primary: primary, to: seriesId, in: db)
                try attachTags(entry.tags, to: seriesId, in: db)
                try attachAuthors(entry.authors, to: seriesId, in: db)
                try attachCollections(
                    entry.collections, settings: collectionSettings, to: seriesId, in: db)
                try writeTrackerLinks(entry.trackerLinks, to: seriesId, in: db)
                try writeHistory(entry, to: seriesId, in: db)
                try touchUpdatedDate(for: seriesId, in: db)
            }

            summary.disconnectedCount += 1
        } catch {
            failures.record(
                "backup restore (disconnected) failed for '\(entry.preferredTitle)' - \(error)",
                level: .error, category: .backup, log: log)
            summary.failures.append(
                Summary.Failure(
                    title: entry.preferredTitle,
                    reason: Failure(error, fallback: "Couldn't restore this series").sentence))
        }
    }

    // MARK: - Shared writes

    private static func writeSeriesState(
        _ entry: LibraryBackup.SeriesEntry,
        for seriesId: SeriesRecord.ID,
        in db: Database
    ) throws {
        _ =
            try SeriesRecord
            .filter(key: seriesId.rawValue)
            .updateAll(
                db,
                SeriesRecord.Columns.inLibrary.set(to: true),
                SeriesRecord.Columns.addedDate.set(
                    to: Date(timeIntervalSince1970: TimeInterval(entry.addedDate))),
                SeriesRecord.Columns.lastReadDate.set(
                    to: Date(timeIntervalSince1970: TimeInterval(entry.lastReadDate))),
                SeriesRecord.Columns.status.set(
                    to: (Status(rawValue: entry.status) ?? .planning).rawValue),
                SeriesRecord.Columns.orientation.set(
                    to: (Orientation(rawValue: entry.orientation) ?? .unknown).rawValue),
                SeriesRecord.Columns.showAllChapters.set(to: entry.showAllChapters),
                SeriesRecord.Columns.numbering.set(to: numbering(from: entry).rawValue),
                SeriesRecord.Columns.chapterSort.set(
                    to: (ChapterSort(rawValue: entry.chapterSort) ?? .numberDescending).rawValue)
            )
    }

    private static func numbering(from entry: LibraryBackup.SeriesEntry) -> ChapterNumbering {
        if let stored = ChapterNumbering(rawValue: entry.numbering) { return stored }
        return entry.showHalfChapters ? .all : .whole
    }

    private static func touchUpdatedDate(for seriesId: SeriesRecord.ID, in db: Database) throws {
        let latest = try Date.fetchOne(
            db,
            sql: """
                SELECT MAX(c.\(ChapterRecord.Columns.publishedDate.name))
                FROM \(ChapterRecord.databaseTableName) c
                JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
                WHERE o.\(OriginRecord.Columns.seriesId.name) = ?
                """,
            arguments: [seriesId.rawValue]
        )
        guard let latest else { return }
        _ =
            try SeriesRecord
            .filter(key: seriesId.rawValue)
            .updateAll(db, SeriesRecord.Columns.updatedDate.set(to: latest))
    }

    private static func resolvingSourceSlugs(
        _ series: [LibraryBackup.SeriesEntry],
        _ slugs: [String: String]
    ) -> [LibraryBackup.SeriesEntry] {
        series.map { entry in
            var entry = entry
            entry.origins = entry.origins.map { origin in
                var origin = origin
                if let slug = slugs[origin.sourceSlug] { origin.sourceSlug = slug }
                return origin
            }
            return entry
        }
    }

    private static func seriesDetail(
        _ entry: LibraryBackup.SeriesEntry,
        _ origin: LibraryBackup.SeriesEntry.OriginEntry
    ) -> SeriesDetail {
        SeriesDetail(
            slug: origin.seriesSlug,
            title: origin.title.isEmpty ? entry.preferredTitle : origin.title,
            altTitles: origin.altTitles,
            synopsis: origin.synopsis,
            url: URL(string: origin.url) ?? URL(fileURLWithPath: "/"),
            classification: Classification(rawValue: origin.classification) ?? .Unknown,
            publication: Publication(rawValue: origin.publication) ?? .Unknown,
            covers: origin.covers.compactMap(URL.init(string:)),
            tags: entry.tags,
            authors: entry.authors
        )
    }

    private static func seedSecondaryOrigins(
        _ entry: LibraryBackup.SeriesEntry,
        primary: LibraryBackup.SeriesEntry.OriginEntry,
        to seriesId: SeriesRecord.ID,
        in db: Database
    ) throws {
        let isPrimary = { (o: LibraryBackup.SeriesEntry.OriginEntry) in
            o.sourceSlug == primary.sourceSlug && o.seriesSlug == primary.seriesSlug
        }

        for origin in entry.origins where !isPrimary(origin) {
            let sourceId =
                try SourceRecord
                .select(SourceRecord.Columns.id, as: SourceRecord.ID.self)
                .filter(SourceRecord.Columns.slug == origin.sourceSlug)
                .fetchOne(db)

            let known =
                try OriginRecord
                .filter(OriginRecord.Columns.sourceId == sourceId)
                .filter(OriginRecord.Columns.slug == origin.seriesSlug)
                .fetchOne(db)
            if let known, let knownId = known.id {
                try seedChapters(origin.chapters, for: knownId, in: db)
                try seedScanlatorPriorities(origin.scanlatorPriorities, for: knownId, in: db)
                try seedMetadata(origin, seriesId: seriesId, originId: knownId, in: db)
                continue
            }

            var record = OriginRecord(
                seriesId: seriesId,
                sourceId: sourceId,
                slug: origin.seriesSlug,
                url: origin.url,
                priority: Int(origin.priority)
            )
            try record.insert(db)
            guard let newId = record.id else { throw RecordError.missingIdentifier }

            try seedChapters(origin.chapters, for: newId, in: db)
            try seedScanlatorPriorities(origin.scanlatorPriorities, for: newId, in: db)
            try seedMetadata(origin, seriesId: seriesId, originId: newId, in: db)
        }
    }

    private static func seedMetadata(
        _ origin: LibraryBackup.SeriesEntry.OriginEntry,
        seriesId: SeriesRecord.ID,
        originId: OriginRecord.ID,
        in db: Database
    ) throws {
        var metadata = try MetadataRecord.adopt(
            seriesId: seriesId,
            supplier: MetadataRecord.supplier(source: origin.sourceSlug, origin: origin.seriesSlug),
            originId: originId,
            in: db
        )

        _ = try metadata.updateChanges(db) {
            $0.synopsis = origin.synopsis
            $0.classification = Classification(rawValue: origin.classification) ?? .Unknown
            $0.publication = Publication(rawValue: origin.publication) ?? .Unknown
        }

        guard let metadataId = metadata.id else { return }

        for value in ([origin.title] + origin.altTitles) where !value.isEmpty {
            _ = try TitleRecord.findOrCreate(
                TitleRecord(id: nil, seriesId: seriesId, metadataId: metadataId, value: value),
                in: db
            )
        }

        for url in origin.covers.compactMap(URL.init(string:)) {
            _ = try CoverRecord.findOrCreate(
                CoverRecord(
                    id: nil, seriesId: seriesId, metadataId: metadataId, url: url, path: nil),
                in: db
            )
        }
    }

    private static func seedScanlatorPriorities(
        _ priorities: [LibraryBackup.SeriesEntry.ScanlatorPriority],
        for originId: OriginRecord.ID,
        in db: Database
    ) throws {
        for entry in priorities where !entry.scanlator.isEmpty {
            let scanlator = try ScanlatorRecord.findOrCreate(
                ScanlatorRecord(id: nil, name: entry.scanlator), in: db)
            guard let scanlatorId = scanlator.id else { continue }

            var record = OriginScanlatorPriorityRecord(
                originId: originId,
                scanlatorId: scanlatorId,
                priority: Int(entry.priority)
            )
            try record.insert(db, onConflict: .replace)
        }
    }

    private static func seedChapters(
        _ chapters: [LibraryBackup.SeriesEntry.ChapterEntry],
        for originId: OriginRecord.ID,
        in db: Database
    ) throws {
        guard !chapters.isEmpty else { return }

        let existing =
            try ChapterRecord
            .filter(ChapterRecord.Columns.originId == originId)
            .fetchAll(db)
        let existingSlugs = Set(existing.map(\.slug))

        var scanlators: [String: ScanlatorRecord.ID] = [:]
        for chapterEntry in chapters where scanlators[chapterEntry.scanlator] == nil {
            let scanlator = try ScanlatorRecord.findOrCreate(
                ScanlatorRecord(id: nil, name: chapterEntry.scanlator),
                in: db
            )
            if let scanlatorId = scanlator.id {
                scanlators[chapterEntry.scanlator] = scanlatorId
            }
        }

        for chapterEntry in chapters {
            guard !existingSlugs.contains(chapterEntry.slug),
                let scanlatorId = scanlators[chapterEntry.scanlator],
                let language = LanguageCode(rawValue: chapterEntry.language),
                let url = URL(string: chapterEntry.url)
            else { continue }

            var chapter = ChapterRecord(
                id: nil,
                originId: originId,
                scanlatorId: scanlatorId,
                slug: chapterEntry.slug,
                title: chapterEntry.title,
                number: chapterEntry.number,
                publishedDate: Date(
                    timeIntervalSince1970: TimeInterval(chapterEntry.publishedDate)),
                language: language,
                progress: chapterEntry.progress,
                lastReadDate: chapterEntry.hasLastReadDate
                    ? Date(timeIntervalSince1970: TimeInterval(chapterEntry.lastReadDate))
                    : nil,
                url: url,
                path: nil
            )
            try chapter.insert(db)
        }
    }

    private static func attachTags(_ names: [String], to seriesId: SeriesRecord.ID, in db: Database)
        throws
    {
        for name in names {
            _ = try TagRecord.attach(name, to: seriesId, in: db)
        }
    }

    private static func attachAuthors(
        _ names: [String], to seriesId: SeriesRecord.ID, in db: Database
    ) throws {
        for name in names {
            let author = try AuthorRecord.findOrCreate(AuthorRecord(id: nil, name: name), in: db)
            guard let authorId = author.id else { continue }
            var join = SeriesAuthorRecord(seriesId: seriesId, authorId: authorId)
            try join.insert(db, onConflict: .ignore)
        }
    }

    private static func attachCollections(
        _ names: [String], settings: [String: LibraryBackup.CollectionSettings],
        to seriesId: SeriesRecord.ID?, in db: Database
    ) throws {
        guard !names.isEmpty else { return }

        var byLowercasedName = Dictionary(
            uniqueKeysWithValues: try CollectionRecord.fetchAll(db).compactMap { collection in
                collection.id.map { (collection.name.lowercased(), $0) }
            }
        )

        for name in names {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !CollectionRecord.isReserved(trimmed) else { continue }

            let collectionId: CollectionRecord.ID
            if let existing = byLowercasedName[trimmed.lowercased()] {
                collectionId = existing
            } else {
                let matched = settings[trimmed.lowercased()]
                var collection = CollectionRecord(id: nil, name: trimmed)
                collection.hideFromHome = matched?.hideFromHome ?? false
                collection.requiresFaceId = matched?.requiresFaceID ?? false
                collection.skipChapterUpdates = matched?.skipChapterUpdates ?? false
                collection.activityVisibility =
                    matched.flatMap { Visibility(rawValue: $0.activityVisibility) } ?? .unset
                collection.insightsVisibility =
                    matched.flatMap { Visibility(rawValue: $0.insightsVisibility) } ?? .unset
                collection.hideFromRecommendations = matched?.hideFromRecommendations ?? false

                if let description = matched?.description_p, !description.isEmpty {
                    collection.description = description
                }
                if let sort = matched?.sort, let parsed = LibrarySort(rawValue: sort) {
                    collection.sort = parsed
                    collection.sortAscending = matched?.sortAscending ?? false
                }

                if let rule = matched?.rule, !rule.isEmpty {
                    collection.rule = rule
                    collection.ruleEnabled = matched?.ruleEnabled ?? true
                }
                if let order = matched?.order, order > 0 {
                    collection.order = Int(order)
                } else {
                    collection.order =
                        try Int.fetchOne(
                            db,
                            sql: """
                                SELECT COALESCE(MAX("order"), -1) + 1
                                FROM \(CollectionRecord.databaseTableName)
                                """
                        ) ?? 0
                }
                try collection.insert(db)
                guard let id = collection.id else { continue }
                collectionId = id
                byLowercasedName[trimmed.lowercased()] = id
            }

            guard let seriesId else { continue }
            var join = SeriesCollectionRecord(seriesId: seriesId, collectionId: collectionId)
            try join.insert(db, onConflict: .ignore)
        }
    }

    private static func applyPreferredTitle(
        _ value: String,
        to seriesId: SeriesRecord.ID,
        in db: Database
    ) throws {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }

        var title = try TitleRecord.findOrCreate(
            TitleRecord(id: nil, seriesId: seriesId, metadataId: nil, value: value), in: db)

        if title.value != value {
            title.value = value
            try title.update(db)
        }

        _ =
            try SeriesRecord
            .filter(key: seriesId.rawValue)
            .updateAll(db, SeriesRecord.Columns.preferredTitleId.set(to: title.id?.rawValue))
    }

    private static func writeHistory(
        _ entry: LibraryBackup.SeriesEntry,
        to seriesId: SeriesRecord.ID,
        in db: Database
    ) throws {
        let title = entry.preferredTitle

        for event in entry.readingEvents {
            var record = ReadingEventRecord(
                kind: .chapterCompleted,
                seriesId: seriesId,
                seriesTitle: title,
                chapterNumber: event.chapterNumber,
                occurredDate: Date(timeIntervalSince1970: TimeInterval(event.occurredDate))
            )
            try record.insert(db)
        }

        for session in entry.readingSessions {
            var record = ReadingSessionRecord(
                seriesId: seriesId,
                seriesTitle: title,
                pagesRead: Int(session.pagesRead),
                chaptersRead: Int(session.chaptersRead),
                startedDate: Date(timeIntervalSince1970: TimeInterval(session.startedDate)),
                endedDate: Date(timeIntervalSince1970: TimeInterval(session.endedDate))
            )
            try record.insert(db)
        }

        let status = Status(rawValue: entry.status) ?? .planning
        guard !entry.seriesEvents.isEmpty else {
            var record = SeriesEventRecord(
                kind: .added, seriesId: seriesId, seriesTitle: title, status: status,
                occurredDate: Date(timeIntervalSince1970: TimeInterval(entry.addedDate)))
            try record.insert(db)
            return
        }

        for event in entry.seriesEvents {
            guard let kind = SeriesEventRecord.Kind(rawValue: event.kind) else { continue }
            var record = SeriesEventRecord(
                kind: kind,
                seriesId: seriesId,
                seriesTitle: event.seriesTitle.isEmpty ? title : event.seriesTitle,
                status: Status(rawValue: event.status) ?? status,
                occurredDate: Date(timeIntervalSince1970: TimeInterval(event.occurredDate))
            )
            try record.insert(db)
        }
    }

    private static func writeTrackerLinks(
        _ links: [LibraryBackup.SeriesEntry.TrackerLink],
        to seriesId: SeriesRecord.ID,
        in db: Database
    ) throws {
        for link in links {
            guard let tracker = Tracker(rawValue: link.tracker) else { continue }

            var record = SeriesTrackerRecord(
                seriesId: seriesId,
                tracker: tracker,
                remoteId: link.remoteID,
                remoteEntryId: link.hasRemoteEntryID ? link.remoteEntryID : nil,
                remoteTitle: link.remoteTitle,
                remoteStatus: link.hasRemoteStatus ? Status(rawValue: link.remoteStatus) : nil,
                remoteProgress: Int(link.remoteProgress),
                remoteScore: link.hasRemoteScore ? Int(link.remoteScore) : nil,
                totalChapters: link.hasTotalChapters ? Int(link.totalChapters) : nil
            )
            try record.insert(db, onConflict: .replace)
        }
    }
}
