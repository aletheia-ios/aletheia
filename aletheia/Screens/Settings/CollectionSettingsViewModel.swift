//
//  CollectionSettingsViewModel.swift
//  aletheia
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

    private(set) var collections: [CollectionRecord] = []
    private(set) var members: [Member] = []
    private(set) var isLoading = false
    private(set) var isLoadingMembers = false
    private(set) var isSaving = false

    private var loadedMembers: CollectionRecord.ID?

    struct Member: Identifiable, Equatable {
        let id: SeriesRecord.ID
        let title: String
        let cover: URL?
        let inLibrary: Bool
    }

    init(database: DatabaseClient, assets: Compositor.Assets) {
        self.database = database
        self.assets = assets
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

        try? await database.writer.write { db in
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
        defer { isLoadingMembers = false }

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
                inLibrary: $0.inLibrary
            )
        }
    }

    func remove(_ series: SeriesRecord.ID, from collection: CollectionRecord.ID) async {
        try? await database.writer.write { db in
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

        try? await database.writer.write { db in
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
        try? await database.writer.write { db in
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
        try? await database.writer.write { db in
            _ = try CollectionRecord.deleteOne(db, key: id.rawValue)
        }
        await load()
    }

    func setHideFromHome(_ value: Bool, for id: CollectionRecord.ID) async {
        try? await database.writer.write { db in
            _ =
                try CollectionRecord
                .filter(key: id.rawValue)
                .updateAll(db, CollectionRecord.Columns.hideFromHome.set(to: value))
        }
        await load()
    }

    func setSkipChapterUpdates(_ value: Bool, for id: CollectionRecord.ID) async {
        try? await database.writer.write { db in
            _ =
                try CollectionRecord
                .filter(key: id.rawValue)
                .updateAll(db, CollectionRecord.Columns.skipChapterUpdates.set(to: value))
        }
        await load()
    }

    func setRequiresFaceId(_ value: Bool, for id: CollectionRecord.ID) async {
        try? await database.writer.write { db in
            _ =
                try CollectionRecord
                .filter(key: id.rawValue)
                .updateAll(db, CollectionRecord.Columns.requiresFaceId.set(to: value))
        }
        await load()
    }
}
