//
//  CollectionSettingsViewModel.swift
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
final class CollectionSettingsViewModel {
    private let database: DatabaseClient
    private let assets: Compositor.Assets
    private let rules: Compositor.Rules
    private let lists: SourceLists?

    private(set) var collections: [CollectionRecord] = []
    private(set) var members: [Member] = []
    private(set) var isLoading = false
    private(set) var isLoadingMembers = false
    private(set) var isSaving = false

    private var loadedMembers: CollectionRecord.ID?

    struct Option: Identifiable, Hashable {
        let label: String
        let value: String
        var id: String { value }
    }

    private(set) var vocabulary: [RuleField.Reference: [Option]] = [:]

    struct Member: Identifiable, Equatable {
        let id: SeriesRecord.ID
        let title: String
        let cover: URL?
        let inLibrary: Bool
        var sourceId: Int64? = nil
    }

    init(
        database: DatabaseClient, assets: Compositor.Assets, rules: Compositor.Rules,
        lists: SourceLists? = nil
    ) {
        self.database = database
        self.assets = assets
        self.rules = rules
        self.lists = lists
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }

        collections =
            (try? await database.reader.read { db in
                try CollectionRecord.order(CollectionRecord.Columns.order.asc).fetchAll(db)
            }) ?? []
    }

    func create(_ draft: CollectionForm.Draft) async {
        isSaving = true
        defer { isSaving = false }

        await write { db in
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
        await load()
    }

    func loadMembers(for id: CollectionRecord.ID) async {
        if loadedMembers != id {
            members = []
            loadedMembers = id
        }

        isLoadingMembers = true

        #if DEBUG
            var held = false

            defer { isLoadingMembers = held }

            do { try await DemoMode.park("settings-collection-members") } catch {
                held = true
                return
            }
        #else
            defer { isLoadingMembers = false }
        #endif

        let rows: [EntryView] =
            (try? await database.reader.read { db in
                let ids =
                    try SeriesCollectionRecord
                    .filter(SeriesCollectionRecord.Columns.collectionId == id)
                    .order(SeriesCollectionRecord.Columns.order.asc)
                    .fetchAll(db)
                    .map(\.seriesId)

                let entries =
                    try EntryView
                    .filter(ids.map(\.rawValue).contains(EntryView.Columns.seriesId))
                    .fetchAll(db)

                let byId = Dictionary(
                    entries.map { ($0.seriesId, $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                return ids.compactMap { byId[$0.rawValue] }
            }) ?? []

        members = rows.map {
            Member(
                id: SeriesRecord.ID(rawValue: $0.seriesId),
                title: $0.title,
                cover: assets.local(for: $0.path) ?? $0.cover,
                inLibrary: $0.inLibrary,
                sourceId: $0.sourceId
            )
        }
    }

    func remove(_ series: SeriesRecord.ID, from collection: CollectionRecord.ID) async {
        await write { db in
            _ =
                try SeriesCollectionRecord
                .filter(SeriesCollectionRecord.Columns.seriesId == series)
                .filter(SeriesCollectionRecord.Columns.collectionId == collection)
                .deleteAll(db)
        }
        await loadMembers(for: collection)
    }

    func update(_ id: CollectionRecord.ID, name: String, description: String?) async {
        isSaving = true
        defer { isSaving = false }

        await write { db in
            _ =
                try CollectionRecord
                .filter(key: id.rawValue)
                .updateAll(
                    db,
                    CollectionRecord.Columns.name.set(to: name),
                    CollectionRecord.Columns.description.set(to: description),
                    CollectionRecord.Columns.updatedDate.set(to: Date.now)
                )
        }
        await load()
    }

    func reorder(_ ids: [CollectionRecord.ID]) async {
        await write { db in
            for (index, id) in ids.enumerated() {
                _ =
                    try CollectionRecord
                    .filter(key: id.rawValue)
                    .updateAll(db, CollectionRecord.Columns.order.set(to: index))
            }
        }
        await load()
    }

    func delete(_ id: CollectionRecord.ID) async {
        await write { db in
            _ = try CollectionRecord.deleteOne(db, key: id.rawValue)
        }
        await load()
    }

    func setHideFromHome(_ value: Bool, for id: CollectionRecord.ID) async {
        await write { db in
            _ =
                try CollectionRecord
                .filter(key: id.rawValue)
                .updateAll(db, CollectionRecord.Columns.hideFromHome.set(to: value))
        }
        await load()
    }

    func setRule(_ rule: Rule?, for id: CollectionRecord.ID) async {
        isSaving = true
        defer { isSaving = false }

        do {
            let encoded = try rule?.encoded()

            let frozen = try await database.writer.write { db in
                _ =
                    try CollectionRecord
                    .filter(key: id.rawValue)
                    .updateAll(
                        db,
                        CollectionRecord.Columns.rule.set(to: encoded),
                        CollectionRecord.Columns.updatedDate.set(to: Date.now)
                    )

                return try CollectionRules.reconcile(in: db)
            }

            rules.replace(frozen)
        } catch {
            AppLog.shared.log("rule save failed - \(error)", level: .error, category: .library)
        }

        await load()
        await loadMembers(for: id)
    }

    enum Change {
        case added
        case removed
        case kept
    }

    struct Preview: Identifiable, Equatable {
        let member: Member
        let change: Change
        var id: SeriesRecord.ID { member.id }
    }

    private(set) var preview: [Preview] = []
    private(set) var isLoadingPreview = false

    func loadPreview(for id: CollectionRecord.ID) async {
        isLoadingPreview = true
        defer { isLoadingPreview = false }

        #if DEBUG
            do { try await DemoMode.park("settings-collection-rebuild") } catch { return }
        #endif

        let rows: [Preview] =
            (try? await database.reader.read { db -> [Preview] in
                guard let record = try CollectionRecord.fetchOne(db, key: id.rawValue),
                    let rule = Rule.decode(record.rule)
                else { return [] }

                let matched = try CollectionRules.matches(rule, series: nil, in: db)

                let present = Set(
                    try SeriesCollectionRecord
                        .filter(SeriesCollectionRecord.Columns.collectionId == id)
                        .fetchAll(db)
                        .map(\.seriesId))

                let union = matched.union(present)
                guard !union.isEmpty else { return [] }

                let entries =
                    try EntryView
                    .filter(union.map(\.rawValue).contains(EntryView.Columns.seriesId))
                    .fetchAll(db)

                return entries.map { entry in
                    let seriesId = SeriesRecord.ID(rawValue: entry.seriesId)
                    let change: Change =
                        switch (matched.contains(seriesId), present.contains(seriesId)) {
                        case (true, false): .added
                        case (false, true): .removed
                        default: .kept
                        }

                    return Preview(
                        member: Member(
                            id: seriesId,
                            title: entry.title,
                            cover: assets.local(for: entry.path) ?? entry.cover,
                            inLibrary: entry.inLibrary,
                            sourceId: entry.sourceId
                        ),
                        change: change)
                }
            }) ?? []

        preview = rows
    }

    func missing(in rule: Rule) async -> Set<RuleResolver.Key> {
        (try? await database.reader.read { db in
            try RuleResolver.resolve(rule, in: db).missing
        }) ?? []
    }

    func sourceNames(for missing: Set<RuleResolver.Key>) async -> [String: String] {
        let slugs = Set(missing.filter { $0.reference == .source }.map(\.name))
        guard !slugs.isEmpty, let lists else { return [:] }

        let entries = ((try? await lists.all()) ?? []).flatMap { $0.index?.sources ?? [] }
        return Dictionary(
            entries.filter { slugs.contains($0.slug) }.map { ($0.slug, $0.name) },
            uniquingKeysWith: { first, _ in first })
    }

    func matchCount(for rule: Rule) async -> Int {
        let matched =
            (try? await database.reader.read { db in
                try CollectionRules.matches(rule, series: nil, in: db)
            }) ?? []

        return matched.count
    }

    func rebuild(_ id: CollectionRecord.ID) async {
        isSaving = true
        defer { isSaving = false }

        await write { db in
            try CollectionRules.rebuild(id, in: db)
        }

        await load()
        await loadMembers(for: id)
    }

    func setRuleEnabled(_ value: Bool, for id: CollectionRecord.ID) async {
        let frozen = await write { db -> Set<CollectionRecord.ID> in
            _ =
                try CollectionRecord
                .filter(key: id.rawValue)
                .updateAll(db, CollectionRecord.Columns.ruleEnabled.set(to: value))

            return try CollectionRules.reconcile(in: db)
        }

        if let frozen { rules.replace(frozen) }
        await load()
        await loadMembers(for: id)
    }

    func loadVocabulary() async {
        let loaded =
            (try? await database.reader.read { db -> [RuleField.Reference: [Option]] in
                let tags =
                    try TagRecord
                    .filter(TagRecord.Columns.canonicalId == nil)
                    .order(TagRecord.Columns.displayName.asc)
                    .fetchAll(db)
                    .map { Option(label: $0.displayName, value: $0.displayName) }

                let authors =
                    try AuthorRecord
                    .order(AuthorRecord.Columns.name.asc)
                    .fetchAll(db)
                    .map { Option(label: $0.name, value: $0.name) }

                let scanlators =
                    try ScanlatorRecord
                    .order(ScanlatorRecord.Columns.name.asc)
                    .fetchAll(db)
                    .map { Option(label: $0.name, value: $0.name) }

                let sources =
                    try SourceRecord
                    .filter(SourceRecord.Columns.installed == true)
                    .order(SourceRecord.Columns.name.asc)
                    .fetchAll(db)
                    .map { Option(label: $0.name, value: $0.slug) }

                let collections =
                    try CollectionRecord
                    .filter(CollectionRecord.Columns.rule == nil)
                    .order(CollectionRecord.Columns.name.asc)
                    .fetchAll(db)
                    .map { Option(label: $0.name, value: $0.name) }

                return [
                    .tag: tags,
                    .author: authors,
                    .scanlator: scanlators,
                    .source: sources,
                    .collection: collections,
                ]
            }) ?? [:]

        vocabulary = loaded
    }

    func setSkipChapterUpdates(_ value: Bool, for id: CollectionRecord.ID) async {
        await write { db in
            _ =
                try CollectionRecord
                .filter(key: id.rawValue)
                .updateAll(db, CollectionRecord.Columns.skipChapterUpdates.set(to: value))
        }
        await load()
    }

    func setActivityVisibility(_ value: Visibility, for id: CollectionRecord.ID) async {
        await write { db in
            _ =
                try CollectionRecord
                .filter(key: id.rawValue)
                .updateAll(db, CollectionRecord.Columns.activityVisibility.set(to: value.rawValue))
        }
        await load()
    }

    func setInsightsVisibility(_ value: Visibility, for id: CollectionRecord.ID) async {
        await write { db in
            _ =
                try CollectionRecord
                .filter(key: id.rawValue)
                .updateAll(db, CollectionRecord.Columns.insightsVisibility.set(to: value.rawValue))
        }
        await load()
    }

    func setHideFromRecommendations(_ value: Bool, for id: CollectionRecord.ID) async {
        await write { db in
            _ =
                try CollectionRecord
                .filter(key: id.rawValue)
                .updateAll(db, CollectionRecord.Columns.hideFromRecommendations.set(to: value))
        }
        await load()
    }

    func setRequiresFaceId(_ value: Bool, for id: CollectionRecord.ID) async {
        await write { db in
            _ =
                try CollectionRecord
                .filter(key: id.rawValue)
                .updateAll(db, CollectionRecord.Columns.requiresFaceId.set(to: value))
        }
        await load()
    }

    @discardableResult
    private func write<T: Sendable>(
        _ changes: @Sendable @escaping (Database) throws -> T,
        operation: StaticString = #function
    ) async -> T? {
        do {
            return try await database.writer.write(changes)
        } catch {
            AppLog.shared.log(
                "collection write failed - \(operation), \(error)", category: .library)
            return nil
        }
    }
}
