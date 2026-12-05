//
//  LibraryBackupBuilder.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation
import GRDB
import Tagged

enum LibraryBackupBuilder {
    static func build(database: DatabaseClient, only mangaBakaIds: Set<Int64>? = nil) async throws
        -> LibraryBackup
    {
        try await database.reader.read { db in try build(in: db, only: mangaBakaIds) }
    }

    static func summary(database: DatabaseClient) async throws -> LibraryBackupSummary {
        try await database.reader.read { db in
            let seriesCount =
                try SeriesRecord
                .filter(SeriesRecord.Columns.inLibrary == true)
                .fetchCount(db)

            let chapterCount =
                try Int.fetchOne(
                    db,
                    sql: """
                        SELECT COUNT(*)
                        FROM \(ChapterRecord.databaseTableName) c
                        JOIN \(OriginRecord.databaseTableName) o ON o.id = c.\(ChapterRecord.Columns.originId.name)
                        JOIN \(SeriesRecord.databaseTableName) s ON s.id = o.\(OriginRecord.Columns.seriesId.name)
                        WHERE s.\(SeriesRecord.Columns.inLibrary.name) = 1
                        """
                ) ?? 0

            let tagCount =
                try Int.fetchOne(
                    db,
                    sql: """
                        SELECT COUNT(DISTINCT st.\(SeriesTagRecord.Columns.tagId.name))
                        FROM \(SeriesTagRecord.databaseTableName) st
                        JOIN \(SeriesRecord.databaseTableName) s ON s.id = st.\(SeriesTagRecord.Columns.seriesId.name)
                        WHERE s.\(SeriesRecord.Columns.inLibrary.name) = 1
                        """
                ) ?? 0

            let authorCount =
                try Int.fetchOne(
                    db,
                    sql: """
                        SELECT COUNT(DISTINCT sa.\(SeriesAuthorRecord.Columns.authorId.name))
                        FROM \(SeriesAuthorRecord.databaseTableName) sa
                        JOIN \(SeriesRecord.databaseTableName) s ON s.id = sa.\(SeriesAuthorRecord.Columns.seriesId.name)
                        WHERE s.\(SeriesRecord.Columns.inLibrary.name) = 1
                        """
                ) ?? 0

            let collectionCount = try CollectionRecord.fetchCount(db)

            let trackerLinkCount =
                try Int.fetchOne(
                    db,
                    sql: """
                        SELECT COUNT(*)
                        FROM \(SeriesTrackerRecord.databaseTableName) t
                        JOIN \(SeriesRecord.databaseTableName) s ON s.id = t.\(SeriesTrackerRecord.Columns.seriesId.name)
                        WHERE s.\(SeriesRecord.Columns.inLibrary.name) = 1
                        """
                ) ?? 0

            let sessionCount =
                try Int.fetchOne(
                    db,
                    sql: """
                        SELECT COUNT(*)
                        FROM \(ReadingSessionRecord.databaseTableName) r
                        JOIN \(SeriesRecord.databaseTableName) s ON s.id = r.\(ReadingSessionRecord.Columns.seriesId.name)
                        WHERE s.\(SeriesRecord.Columns.inLibrary.name) = 1
                        """
                ) ?? 0

            return LibraryBackupSummary(
                seriesCount: seriesCount,
                chapterCount: chapterCount,
                tagCount: tagCount,
                authorCount: authorCount,
                collectionCount: collectionCount,
                trackerLinkCount: trackerLinkCount,
                sessionCount: sessionCount
            )
        }
    }

    private static func build(in db: Database, only mangaBakaIds: Set<Int64>?) throws
        -> LibraryBackup
    {
        var request = SeriesRecord.filter(SeriesRecord.Columns.inLibrary == true)
        if let mangaBakaIds {
            let linked =
                try SeriesTrackerRecord
                .filter(SeriesTrackerRecord.Columns.tracker == Tracker.mangaBaka.rawValue)
                .filter(mangaBakaIds.contains(SeriesTrackerRecord.Columns.remoteId))
                .fetchAll(db)
                .map(\.seriesId)
            request = request.filter(linked.contains(SeriesRecord.Columns.id))
        }
        let series = try request.fetchAll(db)
        let seriesIds = series.compactMap(\.id)

        let titlesBySeriesId = Dictionary(
            uniqueKeysWithValues:
                try EntryView
                .filter(seriesIds.map(\.rawValue).contains(EntryView.Columns.seriesId))
                .fetchAll(db)
                .map { ($0.seriesId, $0.title) }
        )

        let origins =
            try OriginRecord
            .filter(seriesIds.contains(OriginRecord.Columns.seriesId))
            .fetchAll(db)
        let originIds = origins.compactMap(\.id)

        let sourcesById = Dictionary(
            uniqueKeysWithValues: try SourceRecord.fetchAll(db).compactMap { source in
                source.id.map { ($0, source) }
            }
        )
        let sourceSlugsById = sourcesById.mapValues(\.slug)
        let successors = try SourceClaimRecord.successors(in: db)

        let chapters =
            try ChapterRecord
            .filter(originIds.contains(ChapterRecord.Columns.originId))
            .fetchAll(db)
        let chaptersByOriginId = Dictionary(grouping: chapters, by: \.originId)

        let scanlatorNamesById = Dictionary(
            uniqueKeysWithValues: try ScanlatorRecord.fetchAll(db).compactMap { scanlator in
                scanlator.id.map { ($0, scanlator.name) }
            }
        )

        let scanlatorPrioritiesByOriginId = Dictionary(
            grouping:
                try OriginScanlatorPriorityRecord
                .filter(originIds.contains(OriginScanlatorPriorityRecord.Columns.originId))
                .fetchAll(db),
            by: \.originId
        )

        let metadata =
            try MetadataRecord
            .filter(originIds.contains(MetadataRecord.Columns.originId))
            .fetchAll(db)
        let metadataByOriginId = Dictionary(
            metadata.compactMap { row in row.originId.map { ($0, row) } },
            uniquingKeysWith: { first, _ in first }
        )
        let metadataIds = metadata.compactMap(\.id)

        let titlesByMetadataId = Dictionary(
            grouping:
                try TitleRecord
                .filter(metadataIds.contains(TitleRecord.Columns.metadataId))
                .fetchAll(db),
            by: { $0.metadataId }
        )
        let coversByMetadataId = Dictionary(
            grouping:
                try CoverRecord
                .filter(metadataIds.contains(CoverRecord.Columns.metadataId))
                .fetchAll(db),
            by: { $0.metadataId }
        )

        let seriesTags =
            try SeriesTagRecord
            .filter(seriesIds.contains(SeriesTagRecord.Columns.seriesId))
            .fetchAll(db)
        let tagNamesById = Dictionary(
            uniqueKeysWithValues: try TagRecord.fetchAll(db).compactMap { tag in
                tag.id.map { ($0, tag.displayName) }
            }
        )
        let tagNamesBySeriesId = Dictionary(
            grouping: seriesTags,
            by: \.seriesId
        ).mapValues { rows in rows.compactMap { tagNamesById[$0.tagId] } }

        let seriesAuthors =
            try SeriesAuthorRecord
            .filter(seriesIds.contains(SeriesAuthorRecord.Columns.seriesId))
            .fetchAll(db)
        let authorNamesById = Dictionary(
            uniqueKeysWithValues: try AuthorRecord.fetchAll(db).compactMap { author in
                author.id.map { ($0, author.name) }
            }
        )
        let authorNamesBySeriesId = Dictionary(
            grouping: seriesAuthors,
            by: \.seriesId
        ).mapValues { rows in rows.compactMap { authorNamesById[$0.authorId] } }

        let excluded: Set<CollectionRecord.ID> =
            mangaBakaIds == nil
            ? []
            : Set(
                try SeriesCollectionRecord
                    .filter(!seriesIds.contains(SeriesCollectionRecord.Columns.seriesId))
                    .fetchAll(db)
                    .map(\.collectionId))
        let seriesCollections =
            try SeriesCollectionRecord
            .filter(seriesIds.contains(SeriesCollectionRecord.Columns.seriesId))
            .fetchAll(db)
            .filter { !excluded.contains($0.collectionId) }
        let collections = try CollectionRecord.fetchAll(db)
            .filter { $0.id.map { !excluded.contains($0) } ?? true }
        let collectionsById = Dictionary(
            uniqueKeysWithValues: collections.compactMap { collection in
                collection.id.map { ($0, collection) }
            }
        )
        let collectionNamesBySeriesId = Dictionary(
            grouping: seriesCollections,
            by: \.seriesId
        ).mapValues { rows in rows.compactMap { collectionsById[$0.collectionId]?.name } }

        let trackerLinks =
            try SeriesTrackerRecord
            .filter(seriesIds.contains(SeriesTrackerRecord.Columns.seriesId))
            .fetchAll(db)
        let trackerLinksBySeriesId = Dictionary(grouping: trackerLinks, by: \.seriesId)

        let originsBySeriesId = Dictionary(grouping: origins, by: \.seriesId)

        let lineage = try SeriesEventRecord.lineage(of: seriesIds, in: db)
        let historyIds = Array(lineage.values.joined())

        let readingEvents =
            try ReadingEventRecord
            .filter(historyIds.contains(ReadingEventRecord.Columns.seriesId))
            .order(ReadingEventRecord.Columns.occurredDate.asc)
            .fetchAll(db)
        let eventsBySeriesId = Dictionary(grouping: readingEvents, by: \.seriesId)

        let readingSessions =
            try ReadingSessionRecord
            .filter(historyIds.contains(ReadingSessionRecord.Columns.seriesId))
            .order(ReadingSessionRecord.Columns.startedDate.asc)
            .fetchAll(db)
        let sessionsBySeriesId = Dictionary(grouping: readingSessions, by: \.seriesId)

        let seriesEvents =
            try SeriesEventRecord
            .filter(historyIds.contains(SeriesEventRecord.Columns.seriesId))
            .order(SeriesEventRecord.Columns.occurredDate.asc, SeriesEventRecord.Columns.id.asc)
            .fetchAll(db)
        let seriesEventsById = Dictionary(grouping: seriesEvents, by: \.seriesId)

        var backup = LibraryBackup()
        backup.exportedByAppVersion = Constants.App.version
        backup.exportedDate = Int64(Date.now.timeIntervalSince1970)
        backup.collectionSettings = collections.map { collection in
            var settings = LibraryBackup.CollectionSettings()
            settings.name = collection.name
            settings.hideFromHome = collection.hideFromHome
            settings.requiresFaceID = collection.requiresFaceId
            settings.skipChapterUpdates = collection.skipChapterUpdates
            settings.description_p = collection.description ?? ""
            settings.order = Int32(collection.order)
            settings.sort = collection.sort.rawValue
            settings.sortAscending = collection.sortAscending
            settings.activityVisibility = collection.activityVisibility.rawValue
            settings.insightsVisibility = collection.insightsVisibility.rawValue
            settings.hideFromRecommendations = collection.hideFromRecommendations

            if let rule = collection.rule {
                settings.rule = rule
                settings.ruleEnabled = collection.ruleEnabled
            }

            return settings
        }
        backup.sources = Set(origins.compactMap(\.sourceId)).compactMap { id in
            guard let source = sourcesById[id] else { return nil }

            var entry = LibraryBackup.SourceEntry()
            entry.slug = source.slug
            entry.name = source.name
            entry.version = source.version
            entry.listURL = source.listURL?.absoluteString ?? ""
            entry.baseURL = source.baseURL.absoluteString
            entry.referer = source.referer.absoluteString
            entry.adult = source.adult
            entry.replacedBy = successors[source.slug] ?? ""
            entry.ecosystem = source.ecosystem
            if let externalId = source.externalId {
                entry.externalID = externalId
            }
            return entry
        }
        backup.series = series.compactMap { row in
            guard let seriesId = row.id else { return nil }

            var entry = LibraryBackup.SeriesEntry()
            entry.preferredTitle = titlesBySeriesId[seriesId.rawValue] ?? ""
            entry.status = row.status.rawValue
            entry.addedDate = Int64(row.addedDate.timeIntervalSince1970)
            entry.lastReadDate = Int64(row.lastReadDate.timeIntervalSince1970)
            entry.orientation = row.orientation.rawValue
            entry.showAllChapters = row.showAllChapters
            entry.numbering = row.numbering.rawValue
            entry.chapterSort = row.chapterSort.rawValue
            entry.showHalfChapters = row.numbering != .whole

            entry.origins = (originsBySeriesId[seriesId] ?? []).compactMap { origin in
                guard let originId = origin.id else { return nil }

                var originEntry = LibraryBackup.SeriesEntry.OriginEntry()
                originEntry.sourceSlug = origin.sourceId.flatMap { sourceSlugsById[$0] } ?? ""
                originEntry.seriesSlug = origin.slug
                originEntry.priority = Int32(origin.priority)
                originEntry.url = origin.url

                if let row = metadataByOriginId[originId] {
                    originEntry.synopsis = row.synopsis
                    originEntry.classification = row.classification.rawValue
                    originEntry.publication = row.publication.rawValue

                    let titles = (titlesByMetadataId[row.id] ?? []).map(\.value)
                    originEntry.title = titles.first ?? ""
                    originEntry.altTitles = Array(titles.dropFirst())
                    originEntry.covers = (coversByMetadataId[row.id] ?? []).map(
                        \.url.absoluteString)
                }

                originEntry.scanlatorPriorities = (scanlatorPrioritiesByOriginId[originId] ?? [])
                    .compactMap { row in
                        guard let name = scanlatorNamesById[row.scanlatorId] else { return nil }
                        var priority = LibraryBackup.SeriesEntry.ScanlatorPriority()
                        priority.scanlator = name
                        priority.priority = Int32(row.priority)
                        return priority
                    }
                originEntry.chapters = (chaptersByOriginId[originId] ?? []).map { chapter in
                    var chapterEntry = LibraryBackup.SeriesEntry.ChapterEntry()
                    chapterEntry.number = chapter.number
                    chapterEntry.slug = chapter.slug
                    chapterEntry.title = chapter.title
                    chapterEntry.url = chapter.url.absoluteString
                    chapterEntry.language = chapter.language.rawValue
                    chapterEntry.scanlator = scanlatorNamesById[chapter.scanlatorId] ?? ""
                    chapterEntry.publishedDate = Int64(chapter.publishedDate.timeIntervalSince1970)
                    chapterEntry.addedDate = Int64(chapter.addedDate.timeIntervalSince1970)
                    chapterEntry.progress = chapter.progress
                    if let lastReadDate = chapter.lastReadDate {
                        chapterEntry.lastReadDate = Int64(lastReadDate.timeIntervalSince1970)
                    }
                    return chapterEntry
                }
                return originEntry
            }

            entry.tags = tagNamesBySeriesId[seriesId] ?? []
            entry.authors = authorNamesBySeriesId[seriesId] ?? []
            entry.collections = collectionNamesBySeriesId[seriesId] ?? []

            entry.trackerLinks = (trackerLinksBySeriesId[seriesId] ?? []).map { link in
                var trackerLink = LibraryBackup.SeriesEntry.TrackerLink()
                trackerLink.tracker = link.tracker.rawValue
                trackerLink.remoteID = link.remoteId
                if let remoteEntryId = link.remoteEntryId {
                    trackerLink.remoteEntryID = remoteEntryId
                }
                trackerLink.remoteTitle = link.remoteTitle
                if let remoteStatus = link.remoteStatus {
                    trackerLink.remoteStatus = remoteStatus.rawValue
                }
                trackerLink.remoteProgress = Int32(link.remoteProgress)
                if let remoteScore = link.remoteScore {
                    trackerLink.remoteScore = Int32(remoteScore)
                }
                if let totalChapters = link.totalChapters {
                    trackerLink.totalChapters = Int32(totalChapters)
                }
                return trackerLink
            }

            let history = lineage[seriesId] ?? [seriesId]

            entry.readingEvents = history.flatMap { eventsBySeriesId[$0] ?? [] }
                .sorted { $0.occurredDate < $1.occurredDate }
                .map { row in
                    var event = LibraryBackup.SeriesEntry.ReadingEvent()
                    event.chapterNumber = row.chapterNumber
                    event.occurredDate = Int64(row.occurredDate.timeIntervalSince1970)
                    return event
                }

            entry.readingSessions = history.flatMap { sessionsBySeriesId[$0] ?? [] }
                .sorted { $0.startedDate < $1.startedDate }
                .map { row in
                    var session = LibraryBackup.SeriesEntry.ReadingSession()
                    session.pagesRead = Int32(row.pagesRead)
                    session.chaptersRead = Int32(row.chaptersRead)
                    session.startedDate = Int64(row.startedDate.timeIntervalSince1970)
                    session.endedDate = Int64(row.endedDate.timeIntervalSince1970)
                    return session
                }

            entry.seriesEvents =
                history
                .flatMap { seriesEventsById[$0] ?? [] }
                .sorted {
                    ($0.occurredDate, $0.id?.rawValue ?? 0) < (
                        $1.occurredDate, $1.id?.rawValue ?? 0
                    )
                }
                .map { row in
                    var event = LibraryBackup.SeriesEntry.SeriesEvent()
                    event.kind = row.kind.rawValue
                    event.status = row.status.rawValue
                    event.occurredDate = Int64(row.occurredDate.timeIntervalSince1970)
                    event.seriesTitle = row.seriesTitle
                    return event
                }

            return entry
        }

        return backup
    }
}
