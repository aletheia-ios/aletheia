//
//  LibraryViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Foundation
import GRDB
import Observation
import SwiftUI
import Tagged

@MainActor
@Observable
final class LibraryViewModel {
    private let database: DatabaseClient
    private let assets: Compositor.Assets
    private let registry: Compositor.Registry
    private let privacy: Compositor.Privacy
    private let defaults: UserDefaults

    private(set) var entries: [Entry] = [] {
        didSet {
            invalidate()
            prune()
        }
    }
    private(set) var collections: [Collection] = []

    private(set) var tags: [Option<TagRecord.ID>] = []
    private(set) var authors: [Option<AuthorRecord.ID>] = []
    private(set) var sources: [Option<SourceRecord.ID>] = []
    private(set) var trackers: [Option<TrackerFilter>] = []
    private(set) var scanlators: [Option<ScanlatorRecord.ID>] = []
    private(set) var languages: [Option<LanguageCode>] = []

    private var scanlatorMembership: [SeriesRecord.ID: Set<ScanlatorRecord.ID>] = [:] {
        didSet { invalidate() }
    }
    private var languageMembership: [SeriesRecord.ID: Set<LanguageCode>] = [:] {
        didSet { invalidate() }
    }
    private var collectionsBySeries: [SeriesRecord.ID: Set<CollectionRecord.ID>] = [:] {
        didSet { invalidate() }
    }

    private var tagMembership: [SeriesRecord.ID: Set<TagRecord.ID>] = [:] {
        didSet { invalidate() }
    }
    private var authorMembership: [SeriesRecord.ID: Set<AuthorRecord.ID>] = [:] {
        didSet { invalidate() }
    }
    private var sourceMembership: [SeriesRecord.ID: Set<SourceRecord.ID>] = [:] {
        didSet { invalidate() }
    }
    private var trackerMembership: [SeriesRecord.ID: Set<Tracker>] = [:] {
        didSet { invalidate() }
    }
    private var downloaded: Set<SeriesRecord.ID> = [] {
        didSet { invalidate() }
    }
    private(set) var isLoading = false
    private var hasLoaded = false
    private(set) var isSaving = false
    private(set) var failure: Failure?
    var actionFailure: Failure?

    var selection: Set<SeriesRecord.ID>?

    var searchText = ""

    var sort: LibrarySort = Preferences.Default.librarySort {
        didSet {
            defaults.set(sort.rawValue, forKey: Preferences.Key.librarySort)
        }
    }

    var ascending = Preferences.Default.librarySortAscending {
        didSet {
            defaults.set(ascending, forKey: Preferences.Key.librarySortAscending)
        }
    }

    private var membership: [CollectionRecord.ID: Set<SeriesRecord.ID>] = [:]

    private var matches: Set<SeriesRecord.ID>? { didSet { invalidate() } }

    @ObservationIgnored private var cachedFiltered: [Entry]?

    private func invalidate() {
        cachedFiltered = nil
    }

    init(
        database: DatabaseClient, assets: Compositor.Assets, registry: Compositor.Registry,
        privacy: Compositor.Privacy, defaults: UserDefaults = .standard
    ) {
        self.database = database
        self.assets = assets
        self.registry = registry
        self.privacy = privacy
        self.defaults = defaults

        if let stored = defaults.string(forKey: Preferences.Key.librarySort),
            let sort = LibrarySort(rawValue: stored)
        {
            self.sort = sort
        }

        if defaults.object(forKey: Preferences.Key.librarySortAscending) != nil {
            ascending = defaults.bool(forKey: Preferences.Key.librarySortAscending)
        }

        if let data = defaults.data(forKey: Preferences.Key.libraryFilter),
            let stored = try? JSONDecoder().decode(LibraryFilter.self, from: data)
        {
            if stored == LibraryFilter() {
                defaults.removeObject(forKey: Preferences.Key.libraryFilter)
            } else {
                filter = stored
            }
        }
    }

    var isEmpty: Bool { entries.isEmpty }

    var filter = LibraryFilter() {
        didSet {
            invalidate()
            guard filter != LibraryFilter() else {
                defaults.removeObject(forKey: Preferences.Key.libraryFilter)
                return
            }
            guard let data = try? JSONEncoder().encode(filter) else { return }
            defaults.set(data, forKey: Preferences.Key.libraryFilter)
        }
    }

    var isFiltered: Bool {
        !searchText.isEmpty || filter.isActive
    }

    func clearFilters() {
        searchText = ""
        filter.clear()
    }

    var filtered: [Entry] {
        if let cachedFiltered { return cachedFiltered }

        let result = computeFiltered()
        cachedFiltered = result
        return result
    }

    private func computeFiltered() -> [Entry] {
        var result = entries

        if let matches {
            result = result.filter { matches.contains($0.id) }
        }

        if filter.isActive {
            result = result.filter {
                filter.matches($0)
                    && filter.matches(
                        tagIDs: tagMembership[$0.id] ?? [],
                        authorIDs: authorMembership[$0.id] ?? [],
                        sourceIDs: sourceMembership[$0.id] ?? [],
                        linked: trackerMembership[$0.id] ?? [],
                        downloaded: downloaded.contains($0.id),
                        collectionIDs: collectionsBySeries[$0.id] ?? [],
                        scanlatorIDs: scanlatorMembership[$0.id] ?? [],
                        languages: languageMembership[$0.id] ?? []
                    )
            }
        }

        return result
    }

    var sections: [Section] {
        let base = filtered
        guard !base.isEmpty else { return [] }

        var result: [Section] = []

        let uncategorized = entries.filter { entry in
            !membership.values.contains { $0.contains(entry.id) }
        }

        if !uncategorized.isEmpty {
            let ids = Set(uncategorized.map(\.id))
            let matched = base.filter { ids.contains($0.id) }
            result.append(
                Section(
                    id: .uncategorized, name: "Uncategorised",
                    entries: sort.sort(matched, ascending: ascending),
                    total: uncategorized.count,
                    sort: sort,
                    ascending: ascending,
                    isFilteredOut: matched.isEmpty))
        }

        for collection in collections {
            let members = membership[collection.id] ?? []
            let matched = base.filter { members.contains($0.id) }
            let locked = collection.requiresFaceId && !privacy.isUnlocked(collection.id)
            result.append(
                Section(
                    id: .collection(collection.id), name: collection.name,
                    summary: collection.summary,
                    entries: collection.sort.sort(matched, ascending: collection.ascending),
                    total: collection.total,
                    sort: collection.sort,
                    ascending: collection.ascending,
                    isLocked: locked,
                    isFilteredOut: matched.isEmpty && collection.count > 0,
                    isFiltered: isFiltered))
        }

        return result
    }

    var blurredSeriesIds: Set<SeriesRecord.ID> {
        collections
            .filter { $0.requiresFaceId && !privacy.isUnlocked($0.id) }
            .reduce(into: Set<SeriesRecord.ID>()) { result, collection in
                result.formUnion(membership[collection.id] ?? [])
            }
    }

    var collectionOptions: [Option<CollectionRecord.ID>] {
        collections.map { collection in
            let locked = collection.requiresFaceId && !privacy.isUnlocked(collection.id)
            return Option(
                id: collection.id,
                name: locked ? BrailleText.encode(collection.name) : collection.name,
                count: collection.count, reference: collection.name)
        }
    }

    var tally: Tally {
        var tally = Tally()
        for entry in entries {
            tally.statuses[entry.status, default: 0] += 1
            tally.publications[entry.publication ?? .Unknown, default: 0] += 1
            tally.classifications[entry.classification ?? .Unknown, default: 0] += 1
            if entry.unreadCount > 0 { tally.unread += 1 }
        }
        tally.downloaded = downloaded.count
        return tally
    }

    var selectable: Set<SeriesRecord.ID> {
        Set(sections.filter { !$0.isLocked }.flatMap { $0.entries.map(\.id) })
    }

    var isAllSelected: Bool {
        let selectable = selectable
        return !selectable.isEmpty && selectable.isSubset(of: selection ?? [])
    }

    func toggleSelecting() {
        selection = selection == nil ? [] : nil
    }

    func select(_ id: SeriesRecord.ID, _ selected: Bool) {
        if selected {
            selection?.insert(id)
        } else {
            selection?.remove(id)
        }
    }

    func toggleSelectAll() {
        selection = isAllSelected ? [] : selectable
    }

    private func prune() {
        guard let selection else { return }
        let kept = selection.intersection(entries.map(\.id))
        if kept != selection { self.selection = kept }
    }

    func targets(for series: Set<SeriesRecord.ID>) -> [Target] {
        collections
            .filter { !$0.requiresFaceId || privacy.isUnlocked($0.id) }
            .map { collection in
                Target(
                    id: collection.id, name: collection.name, isSmart: collection.isSmart,
                    holding: series.intersection(membership[collection.id] ?? []).count)
            }
    }

    // MARK: Loading

    func load() async {
        #if DEBUG
            if DemoMode.holds("library") {
                isLoading = true
                return
            }
        #endif

        isLoading = !hasLoaded
        defer {
            isLoading = false
            hasLoaded = true
        }

        do {
            #if DEBUG
                try DemoMode.fault("library")
            #endif

            entries = try await database.reader.read { [assets] db in
                try EntryView
                    .filter(EntryView.Columns.inLibrary == true)
                    .order(EntryView.Columns.addedDate.desc)
                    .fetchAll(db)
                    .map {
                        Entry(
                            id: SeriesRecord.ID(rawValue: $0.seriesId),
                            title: $0.title,
                            cover: assets.local(for: $0.path) ?? $0.cover,
                            unreadCount: $0.unreadCount,
                            status: $0.status,
                            publication: $0.publication,
                            classification: $0.classification,
                            addedDate: $0.addedDate,
                            updatedDate: $0.updatedDate,
                            lastReadDate: $0.lastReadDate,
                            sourceId: $0.sourceId
                        )
                    }
            }
            failure = nil
        } catch {
            failure = Failure(error, fallback: "Couldn't Load Library")
            AppLog.shared.log("library load failed - \(error)", level: .error, category: .library)
        }

        await loadCollections()

        if !filter.isActive { isLoading = false }
        if failure == nil { await loadVocabularies() }
    }

    private func loadVocabularies() async {
        let library = Set(entries.map(\.id))
        guard !library.isEmpty else {
            apply(Vocabularies())
            return
        }

        do {
            let loaded = try await database.reader.read { [registry] db in
                try Self.vocabularies(for: library, registry: registry, in: db)
            }
            apply(loaded)
        } catch {
            AppLog.shared.log(
                "library vocabularies failed - \(error)", level: .error, category: .library)
        }
    }

    private func apply(_ loaded: Vocabularies) {
        tags = loaded.tags
        authors = loaded.authors
        sources = loaded.sources
        trackers = loaded.trackers
        scanlators = loaded.scanlators
        languages = loaded.languages
        tagMembership = loaded.tagMembership
        authorMembership = loaded.authorMembership
        sourceMembership = loaded.sourceMembership
        trackerMembership = loaded.trackerMembership
        scanlatorMembership = loaded.scanlatorMembership
        languageMembership = loaded.languageMembership
        downloaded = loaded.downloaded
    }

    nonisolated private static func vocabularies(
        for library: Set<SeriesRecord.ID>, registry: Compositor.Registry, in db: Database
    ) throws -> Vocabularies {
        var loaded = Vocabularies()

        func pairs(_ column: String) -> String {
            """
            SELECT DISTINCT o.\(OriginRecord.Columns.seriesId.name), c.\(column)
            FROM \(OriginRecord.databaseTableName) o
            JOIN \(ChapterRecord.databaseTableName) c
              ON c.\(ChapterRecord.Columns.originId.name) = o.id
            WHERE c.\(column) IS NOT NULL
            """
        }

        let scanlatorRows = try ScanlatorRecord.fetchAll(db)
        let scanlatorPairs = try Row.fetchAll(
            db, sql: pairs(ChapterRecord.Columns.scanlatorId.name)
        )
        .map { ($0[0] as Int64, $0[1] as Int64) }
        let languagePairs = try Row.fetchAll(db, sql: pairs(ChapterRecord.Columns.language.name))
            .map { ($0[0] as Int64, $0[1] as String) }

        loaded.scanlatorMembership = scanlatorPairs.reduce(into: [:]) { result, row in
            let series = SeriesRecord.ID(rawValue: row.0)
            guard library.contains(series) else { return }
            result[series, default: []].insert(ScanlatorRecord.ID(rawValue: row.1))
        }
        let scanlatorCounts = loaded.scanlatorMembership.values.reduce(
            into: [ScanlatorRecord.ID: Int]()
        ) {
            for id in $1 { $0[id, default: 0] += 1 }
        }
        loaded.scanlators = scanlatorRows.compactMap { scanlator in
            guard let id = scanlator.id, let count = scanlatorCounts[id] else { return nil }
            return Option(id: id, name: scanlator.name, count: count, reference: scanlator.name)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        loaded.languageMembership = languagePairs.reduce(into: [:]) { result, row in
            let series = SeriesRecord.ID(rawValue: row.0)
            guard library.contains(series), let code = LanguageCode(rawValue: row.1) else { return }
            result[series, default: []].insert(code)
        }
        let languageCounts = loaded.languageMembership.values.reduce(into: [LanguageCode: Int]()) {
            for code in $1 { $0[code, default: 0] += 1 }
        }
        loaded.languages = LanguageCode.defaultPriority.compactMap { code in
            languageCounts[code].map {
                Option(id: code, name: code.displayName, count: $0, reference: code.rawValue)
            }
        }

        let tagRows = try TagRecord.fetchAll(db)
        let tagLinks = try SeriesTagRecord.fetchAll(db)
        let authorRows = try AuthorRecord.fetchAll(db)
        let authorLinks = try SeriesAuthorRecord.fetchAll(db)
        let sourceRows = try SourceRecord.fetchAll(db)
        let origins = try OriginRecord.fetchAll(db)
        let links = try SeriesTrackerRecord.fetchAll(db)
        let downloadedOrigins = try Set(
            ChapterRecord
                .filter(ChapterRecord.Columns.path != nil)
                .select(ChapterRecord.Columns.originId, as: OriginRecord.ID.self)
                .distinct()
                .fetchAll(db))

        let owned = tagLinks.filter { library.contains($0.seriesId) }
        loaded.tagMembership = Dictionary(grouping: owned, by: \.seriesId)
            .mapValues { Set($0.map(\.tagId)) }

        let tagCounts = loaded.tagMembership.values.reduce(into: [TagRecord.ID: Int]()) {
            for id in $1 { $0[id, default: 0] += 1 }
        }
        loaded.tags =
            tagRows
            .compactMap { tag in
                guard let id = tag.id, let count = tagCounts[id] else { return nil }
                return Option(
                    id: id, name: tag.displayName, count: count, reference: tag.displayName)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        let ownedAuthors = authorLinks.filter { library.contains($0.seriesId) }
        loaded.authorMembership = Dictionary(grouping: ownedAuthors, by: \.seriesId)
            .mapValues { Set($0.map(\.authorId)) }

        let authorCounts = loaded.authorMembership.values.reduce(into: [AuthorRecord.ID: Int]()) {
            for id in $1 { $0[id, default: 0] += 1 }
        }
        loaded.authors =
            authorRows
            .compactMap { author in
                guard let id = author.id, let count = authorCounts[id] else { return nil }
                return Option(id: id, name: author.name, count: count, reference: author.name)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        let ownedOrigins = origins.filter { library.contains($0.seriesId) }

        loaded.downloaded = Set(
            ownedOrigins.compactMap { origin in
                origin.id.flatMap { downloadedOrigins.contains($0) ? origin.seriesId : nil }
            })

        loaded.sourceMembership = Dictionary(grouping: ownedOrigins, by: \.seriesId)
            .mapValues { group in
                Set(group.map { $0.sourceId ?? LibraryFilter.detachedSource })
            }

        let sourceCounts = loaded.sourceMembership.values.reduce(into: [SourceRecord.ID: Int]()) {
            counts, ids in
            for id in ids { counts[id, default: 0] += 1 }
        }
        var options =
            sourceRows
            .compactMap { source -> Option<SourceRecord.ID>? in
                guard let id = source.id, let count = sourceCounts[id] else { return nil }
                return Option(
                    id: id,
                    name: source.name,
                    artwork: registry.source(slug: source.slug)?.descriptor.icon.map {
                        .file($0)
                    },
                    count: count,
                    version: source.displayedVersion.isEmpty ? nil : source.displayedVersion,
                    hash: source.displayedHash.isEmpty
                        ? nil : String(source.displayedHash.prefix(7)),
                    reference: source.slug
                )
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        options.append(
            Option(
                id: LibraryFilter.detachedSource,
                name: "Disconnected",
                count: sourceCounts[LibraryFilter.detachedSource] ?? 0
            ))

        loaded.sources = options

        let ownedLinks = links.filter { library.contains($0.seriesId) }
        loaded.trackerMembership = Dictionary(grouping: ownedLinks, by: \.seriesId)
            .mapValues { Set($0.map(\.tracker)) }

        let linked = Array(loaded.trackerMembership.values)
        loaded.trackers =
            loaded.trackerMembership.isEmpty
            ? []
            : TrackerFilter.ordered.map { tracker in
                let count =
                    tracker == .untracked
                    ? library.count - loaded.trackerMembership.count
                    : linked.filter { tracker.matches($0) }.count
                return Option(
                    id: tracker, name: tracker.label, artwork: tracker.artwork, count: count)
            }

        return loaded
    }

    func loadCollections() async {
        do {
            let (records, links, inLibrary) = try await database.reader.read { db in
                (
                    try CollectionRecord
                        .order(
                            CollectionRecord.Columns.order.asc,
                            CollectionRecord.Columns.name.asc
                        )
                        .fetchAll(db),
                    try SeriesCollectionRecord.fetchAll(db),
                    try Set(
                        SeriesRecord
                            .filter(SeriesRecord.Columns.inLibrary == true)
                            .select(SeriesRecord.Columns.id, as: SeriesRecord.ID.self)
                            .fetchAll(db))
                )
            }

            membership = Dictionary(grouping: links, by: \.collectionId)
                .mapValues { Set($0.map(\.seriesId)) }
            collectionsBySeries = Dictionary(grouping: links, by: \.seriesId)
                .mapValues { Set($0.map(\.collectionId)) }

            let library = Set(entries.map(\.id))
            collections = records.compactMap { record in
                guard let id = record.id else { return nil }
                return Collection(
                    id: id,
                    name: record.name,
                    summary: record.description,
                    count: membership[id]?.intersection(library).count ?? 0,
                    total: membership[id]?.intersection(inLibrary).count ?? 0,
                    requiresFaceId: record.requiresFaceId,
                    isSmart: record.rule != nil && record.ruleEnabled,
                    sort: record.sort,
                    ascending: record.sortAscending
                )
            }
        } catch {
            AppLog.shared.log(
                "collections load failed - \(error)", level: .error, category: .library)
        }
    }

    func search() async {
        let text = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else {
            withAnimation(.smooth) { matches = nil }
            return
        }

        do {
            let found = try await database.reader.read { db -> Set<SeriesRecord.ID> in
                guard let pattern = FTS5Pattern(matchingAllPrefixesIn: text) else { return [] }

                let ids = try Int64.fetchAll(
                    db,
                    sql: """
                        SELECT rowid FROM \(SeriesFTS5View.databaseTableName)
                        WHERE \(SeriesFTS5View.databaseTableName) MATCH ?
                        """, arguments: [pattern])

                return Set(ids.map { SeriesRecord.ID(rawValue: $0) })
            }

            guard current == text else { return }
            withAnimation(.smooth) { matches = found }
        } catch {
            guard current == text else { return }

            AppLog.shared.log(
                "library search failed - \(error)", level: .error, category: .library)
            withAnimation(.smooth) { matches = [] }
        }
    }

    private var current: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Writes

    func createCollection(_ draft: CollectionForm.Draft) async {
        isSaving = true
        defer { isSaving = false }

        do {
            try await database.writer.write { db in
                let next =
                    try Int.fetchOne(
                        db,
                        sql: """
                            SELECT COALESCE(MAX("order"), -1) + 1
                            FROM \(CollectionRecord.databaseTableName)
                            """
                    ) ?? 0

                var collection = CollectionRecord(
                    name: draft.name,
                    description: draft.description,
                    hideFromHome: draft.hideFromHome,
                    requiresFaceId: draft.requiresFaceId,
                    order: next
                )
                try collection.insert(db)
            }
            await loadCollections()
        } catch {
            actionFailure = Failure(error, fallback: "Couldn't Create Collection")
            AppLog.shared.log(
                "collection create failed - \(error)", level: .error, category: .library)
        }
    }

    func createSmartCollection(_ draft: CollectionForm.Draft, rule: Rule) async -> Set<
        CollectionRecord.ID
    >? {
        isSaving = true
        defer { isSaving = false }

        do {
            let encoded = try rule.encoded()
            let frozen = try await database.writer.write { db in
                let next =
                    try Int.fetchOne(
                        db,
                        sql: """
                            SELECT COALESCE(MAX("order"), -1) + 1
                            FROM \(CollectionRecord.databaseTableName)
                            """
                    ) ?? 0

                var collection = CollectionRecord(
                    name: draft.name,
                    description: draft.description,
                    hideFromHome: draft.hideFromHome,
                    requiresFaceId: draft.requiresFaceId,
                    order: next
                )
                collection.rule = encoded
                collection.ruleEnabled = true
                try collection.insert(db)
                return try CollectionRules.reconcile(in: db)
            }
            await loadCollections()
            return frozen
        } catch {
            actionFailure = Failure(error, fallback: "Couldn't Create Collection")
            AppLog.shared.log(
                "smart collection create failed - \(error)", level: .error, category: .library)
            return nil
        }
    }

    func setSort(_ value: LibrarySort, ascending: Bool, for section: Section) async {
        guard let collectionId = section.collectionId else {
            sort = value
            self.ascending = ascending
            return
        }

        do {
            try await database.writer.write { db in
                _ =
                    try CollectionRecord
                    .filter(key: collectionId.rawValue)
                    .updateAll(
                        db,
                        CollectionRecord.Columns.sort.set(to: value.rawValue),
                        CollectionRecord.Columns.sortAscending.set(to: ascending)
                    )
            }
            await loadCollections()
        } catch {
            actionFailure = Failure(error, fallback: "Couldn't Update Sort")
            AppLog.shared.log(
                "collection sort failed - \(error)", level: .error, category: .library)
        }
    }

    func reorderCollections(_ ids: [CollectionRecord.ID]) async {
        do {
            try await database.writer.write { db in
                for (index, id) in ids.enumerated() {
                    _ =
                        try CollectionRecord
                        .filter(key: id.rawValue)
                        .updateAll(db, CollectionRecord.Columns.order.set(to: index))
                }
            }
            await loadCollections()
        } catch {
            actionFailure = Failure(error, fallback: "Couldn't Reorder Collections")
            AppLog.shared.log(
                "collection reorder failed - \(error)", level: .error, category: .library)
        }
    }

    func markAllRead(_ section: Section) async {
        await markRead(Set(section.entries.map(\.id)))
    }

    func markRead(_ series: Set<SeriesRecord.ID>) async {
        let ids = entries.filter { series.contains($0.id) && $0.unreadCount > 0 }.map(\.id.rawValue)
        guard !ids.isEmpty else { return }

        do {
            try await database.writer.write { db in
                let unread =
                    try BestChapterView
                    .filter(ids.contains(Column("seriesId")))
                    .filter(Column("rank") == 1)
                    .filter(Column("isVisible") == true)
                    .filter(Column("progress") < 1.0)
                    .fetchAll(db)

                for (id, chapters) in Dictionary(grouping: unread, by: \.seriesId) {
                    let seriesId = SeriesRecord.ID(rawValue: id)
                    try ChapterRecord.apply(
                        progress: 1.0, toNumbers: chapters.map(\.number), in: seriesId, db: db)
                    try SeriesTrackerRecord.enqueue(for: seriesId, in: db)
                }
            }
            await load()
        } catch {
            actionFailure = Failure(error, fallback: "Couldn't Mark as Read")
            AppLog.shared.log(
                "marking \(ids.count) series read failed - \(error)", level: .error,
                category: .library)
        }
    }

    func markUnread(_ series: Set<SeriesRecord.ID>) async {
        let ids = series.map(\.rawValue)
        guard !ids.isEmpty else { return }

        do {
            try await database.writer.write { db in
                let started =
                    try BestChapterView
                    .filter(ids.contains(Column("seriesId")))
                    .filter(Column("rank") == 1)
                    .filter(Column("isVisible") == true)
                    .filter(Column("progress") > 0)
                    .fetchAll(db)

                for (id, chapters) in Dictionary(grouping: started, by: \.seriesId) {
                    let seriesId = SeriesRecord.ID(rawValue: id)
                    try ChapterRecord.apply(
                        progress: 0, toNumbers: chapters.map(\.number), in: seriesId,
                        monotonic: false, db: db)
                    try SeriesTrackerRecord.enqueue(for: seriesId, in: db)
                }
            }
            await load()
        } catch {
            actionFailure = Failure(error, fallback: "Couldn't Mark as Unread")
            AppLog.shared.log(
                "marking \(ids.count) series unread failed - \(error)", level: .error,
                category: .library)
        }
    }

    func removeFromLibrary(_ series: Set<SeriesRecord.ID>) async {
        guard !series.isEmpty else { return }

        do {
            #if DEBUG
                try DemoMode.fault("library-action")
            #endif

            try await database.writer.write { db in
                for id in series {
                    try DetailsComposer.Library.set(inLibrary: false, for: id, in: db)
                }
            }
            await load()
        } catch {
            actionFailure = Failure(error, fallback: "Couldn't Remove from Library")
            AppLog.shared.log(
                "removing \(series.count) series from the library failed - \(error)", level: .error,
                category: .library)
        }
    }

    func add(_ series: Set<SeriesRecord.ID>, to collection: CollectionRecord.ID) async {
        let ordered = entries.map(\.id).filter { series.contains($0) }
        guard !ordered.isEmpty else { return }

        do {
            try await database.writer.write { db in
                let members = SeriesCollectionRecord.filter(
                    SeriesCollectionRecord.Columns.collectionId == collection)
                let existing = Set(
                    try members.select(
                        SeriesCollectionRecord.Columns.seriesId, as: SeriesRecord.ID.self
                    )
                    .fetchAll(db))
                let highest =
                    try members.select(max(SeriesCollectionRecord.Columns.order), as: Int.self)
                    .fetchOne(db) ?? nil
                var next = (highest ?? -1) + 1

                for id in ordered where !existing.contains(id) {
                    var link = SeriesCollectionRecord(
                        id: nil, seriesId: id, collectionId: collection, order: next)
                    try link.insert(db)
                    next += 1
                }
            }
            await loadCollections()
        } catch {
            actionFailure = Failure(error, fallback: "Couldn't Add to Collection")
            AppLog.shared.log(
                "adding \(ordered.count) series to collection \(collection) failed - \(error)",
                level: .error, category: .library)
        }
    }

    func remove(_ series: Set<SeriesRecord.ID>, from collection: CollectionRecord.ID) async {
        guard !series.isEmpty else { return }

        do {
            try await database.writer.write { db in
                _ =
                    try SeriesCollectionRecord
                    .filter(SeriesCollectionRecord.Columns.collectionId == collection)
                    .filter(
                        series.map(\.rawValue).contains(SeriesCollectionRecord.Columns.seriesId)
                    )
                    .deleteAll(db)
            }
            await loadCollections()
        } catch {
            actionFailure = Failure(error, fallback: "Couldn't Remove from Collection")
            AppLog.shared.log(
                "removing \(series.count) series from collection \(collection) failed - \(error)",
                level: .error, category: .library)
        }
    }

    func deleteCollection(_ id: CollectionRecord.ID) async {
        do {
            try await database.writer.write { db in
                _ = try CollectionRecord.deleteOne(db, key: id.rawValue)
            }
            await loadCollections()
        } catch {
            actionFailure = Failure(error, fallback: "Couldn't Delete Collection")
            AppLog.shared.log(
                "collection delete failed - \(error)", level: .error, category: .library)
        }
    }
}

extension LibraryViewModel {
    struct Entry: Identifiable, Hashable {
        let id: SeriesRecord.ID
        let title: String
        let cover: URL?
        let unreadCount: Int
        let status: Status
        let publication: Publication?
        let classification: Classification?
        let addedDate: Date
        let updatedDate: Date
        let lastReadDate: Date
        var sourceId: Int64? = nil
    }

    struct Option<Key: Hashable>: Identifiable, Hashable {
        let id: Key
        let name: String
        var artwork: Artwork? = nil
        var count: Int? = nil
        var version: String? = nil
        var hash: String? = nil
        var reference: String? = nil
    }

    struct Vocabularies: Sendable {
        var tags: [Option<TagRecord.ID>] = []
        var authors: [Option<AuthorRecord.ID>] = []
        var sources: [Option<SourceRecord.ID>] = []
        var trackers: [Option<TrackerFilter>] = []
        var scanlators: [Option<ScanlatorRecord.ID>] = []
        var languages: [Option<LanguageCode>] = []
        var tagMembership: [SeriesRecord.ID: Set<TagRecord.ID>] = [:]
        var authorMembership: [SeriesRecord.ID: Set<AuthorRecord.ID>] = [:]
        var sourceMembership: [SeriesRecord.ID: Set<SourceRecord.ID>] = [:]
        var trackerMembership: [SeriesRecord.ID: Set<Tracker>] = [:]
        var scanlatorMembership: [SeriesRecord.ID: Set<ScanlatorRecord.ID>] = [:]
        var languageMembership: [SeriesRecord.ID: Set<LanguageCode>] = [:]
        var downloaded: Set<SeriesRecord.ID> = []
    }

    struct Target: Identifiable, Hashable {
        let id: CollectionRecord.ID
        let name: String
        let isSmart: Bool
        let holding: Int
    }

    struct Tally {
        var statuses: [Status: Int] = [:]
        var publications: [Publication: Int] = [:]
        var classifications: [Classification: Int] = [:]
        var downloaded = 0
        var unread = 0
    }

    struct Collection: Identifiable, Hashable {
        let id: CollectionRecord.ID
        let name: String
        let summary: String?
        let count: Int
        let total: Int
        let requiresFaceId: Bool
        let isSmart: Bool
        let sort: LibrarySort
        let ascending: Bool
    }

    enum SectionID: Hashable {
        case uncategorized
        case collection(CollectionRecord.ID)
    }

    struct Section: Identifiable, Hashable {
        let id: SectionID
        let name: String
        var summary: String?
        let entries: [Entry]
        let total: Int
        let sort: LibrarySort
        let ascending: Bool
        var isLocked: Bool = false
        var isFilteredOut = false
        var isFiltered = false

        var collectionId: CollectionRecord.ID? {
            guard case .collection(let id) = id else { return nil }
            return id
        }
    }
}
