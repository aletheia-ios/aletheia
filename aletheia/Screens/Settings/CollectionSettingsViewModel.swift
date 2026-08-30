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

    private(set) var collections: [CollectionRecord] = []
    private(set) var isLoading = false
    private(set) var isSaving = false

    init(database: DatabaseClient) {
        self.database = database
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
