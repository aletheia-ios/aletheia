//
//  DetailsComposer+Library.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/8/2026.
//

import Foundation
import GRDB
import Observation
import Tagged

extension DetailsComposer {
    @MainActor
    @Observable
    final class Library: DetailsApplying, DetailsWriting {
        private(set) var inLibrary = false
        private(set) var status: Status = .planning

        private(set) var collections: [Collection] = []

        private(set) var saving = false
        private(set) var failure: Failure?

        @ObservationIgnored private var seriesId: SeriesRecord.ID?

        private let database: DatabaseClient

        init(database: DatabaseClient) {
            self.database = database
        }

        func apply(_ stored: Stored) {
            seriesId = stored.series.id

            inLibrary = stored.series.inLibrary
            status = stored.series.status

            let mapped = stored.collections.map {
                Collection(id: $0.id, name: $0.name, count: $0.count, contains: $0.contains)
            }
            if collections != mapped { collections = mapped }
        }

        func clear() {
            failure = nil
        }

        var canToggle: Bool {
            seriesId != nil && !saving
        }

        @discardableResult
        func toggle() async -> Bool {
            guard let seriesId else { return false }

            saving = true
            defer { saving = false }

            let value = !inLibrary

            do {
                #if DEBUG
                    try DemoMode.fault("details-library")
                #endif

                try await database.writer.write { db in
                    try Self.set(inLibrary: value, for: seriesId, in: db)

                    if value {
                        try CollectionRules.reconcile(series: seriesId, in: db)
                    }
                }
                return true
            } catch {
                AppLog.shared.log("library update failed - \(error)", category: .library)
                failure = Failure(error, fallback: "Couldn't Update Library")
                return false
            }
        }

        func toggle(collection id: Int64) async {
            saving = true
            defer { saving = false }

            await join(id)
        }

        func set(status value: Status) async {
            guard let seriesId, value != status else { return }

            saving = true
            defer { saving = false }

            do {
                try await database.writer.write { db in
                    let changed =
                        try SeriesRecord
                        .filter(key: seriesId.rawValue)
                        .filter(SeriesRecord.Columns.status != value.rawValue)
                        .updateAll(db, SeriesRecord.Columns.status.set(to: value.rawValue))

                    if changed > 0 {
                        try SeriesEventRecord.record(.status, for: seriesId, in: db)
                    }

                    try CollectionRules.reconcile(series: seriesId, in: db)
                }
            } catch {
                AppLog.shared.log("series status update failed - \(error)", category: .library)
                failure = Failure(error, fallback: "Couldn't Update Status")
            }
        }

        func create(
            collection draft: CollectionForm.Draft,
            joining: Bool
        ) async {
            saving = true
            defer { saving = false }

            do {
                let id = try await database.writer.write { db -> Int64 in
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

                    guard let id = collection.id else { throw RecordError.missingIdentifier }
                    return id.rawValue
                }

                if joining { await join(id) }
            } catch {
                AppLog.shared.log("collection creation failed - \(error)", category: .library)
                failure = Failure(error, fallback: "Couldn't Create Collection")
            }
        }

        private func join(_ id: Int64) async {
            guard let seriesId else {
                AppLog.shared.log(
                    "collection \(id) toggle skipped - no series yet", level: .warning,
                    category: .details)
                return
            }

            let collectionId = CollectionRecord.ID(rawValue: id)

            do {
                try await database.writer.write { db in
                    let existing =
                        try SeriesCollectionRecord
                        .filter(SeriesCollectionRecord.Columns.seriesId == seriesId)
                        .filter(SeriesCollectionRecord.Columns.collectionId == collectionId)
                        .fetchOne(db)

                    if let existing {
                        try existing.delete(db)
                        return
                    }

                    let highest =
                        try SeriesCollectionRecord
                        .filter(SeriesCollectionRecord.Columns.collectionId == collectionId)
                        .select(max(SeriesCollectionRecord.Columns.order), as: Int.self)
                        .fetchOne(db) ?? nil

                    var link = SeriesCollectionRecord(
                        id: nil,
                        seriesId: seriesId,
                        collectionId: collectionId,
                        order: (highest ?? -1) + 1
                    )
                    try link.insert(db)
                }
            } catch {
                failure = Failure(error, fallback: "Couldn't Update Collection")
                AppLog.shared.log(
                    "collection \(id) toggle failed - \(error)", level: .error, category: .details)
            }
        }
    }
}

extension DetailsComposer.Library {
    struct Collection: Identifiable, Hashable {
        let id: Int64
        let name: String
        let count: Int
        let contains: Bool
    }

    struct Staging: Equatable {
        var status: Status?
        var collections: Set<Int64> = []

        func shown(_ current: Status) -> Status {
            status ?? current
        }

        func joined(_ collection: Collection) -> Bool {
            collections.contains(collection.id) ? !collection.contains : collection.contains
        }

        mutating func takeStatus(current: Status) -> Status? {
            defer { status = nil }
            guard let status, status != current else { return nil }
            return status
        }

        mutating func takeCollections() -> Set<Int64> {
            defer { collections = [] }
            return collections
        }
    }

    nonisolated static func set(
        inLibrary value: Bool,
        for id: SeriesRecord.ID,
        in db: Database
    ) throws {
        let changed =
            try SeriesRecord
            .filter(key: id.rawValue)
            .filter(SeriesRecord.Columns.inLibrary != value)
            .updateAll(
                db,
                SeriesRecord.Columns.inLibrary.set(to: value),
                SeriesRecord.Columns.addedDate.set(to: value ? Date.now : Date.distantPast)
            )

        if changed > 0 {
            try SeriesEventRecord.record(value ? .added : .removed, for: id, in: db)
        }

        guard !value else { return }

        _ =
            try SeriesCollectionRecord
            .filter(SeriesCollectionRecord.Columns.seriesId == id)
            .deleteAll(db)
    }

    nonisolated static func adopt(
        from source: SeriesRecord.ID,
        into target: SeriesRecord.ID,
        in db: Database
    ) throws {
        let links =
            try SeriesCollectionRecord
            .filter(SeriesCollectionRecord.Columns.seriesId == source)
            .fetchAll(db)

        for link in links {
            let highest =
                try SeriesCollectionRecord
                .filter(SeriesCollectionRecord.Columns.collectionId == link.collectionId)
                .select(max(SeriesCollectionRecord.Columns.order), as: Int.self)
                .fetchOne(db) ?? nil

            var adopted = SeriesCollectionRecord(
                id: nil,
                seriesId: target,
                collectionId: link.collectionId,
                order: (highest ?? -1) + 1
            )
            try adopted.insert(db, onConflict: .ignore)
        }
    }
}
