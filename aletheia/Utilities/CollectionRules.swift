//
//  CollectionRules.swift
//  aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import Foundation
import GRDB
import Tagged

enum CollectionRules {
    @discardableResult
    static func reconcile(in db: Database) throws -> Set<CollectionRecord.ID> {
        try reconcile(series: nil, in: db)
    }

    @discardableResult
    static func reconcile(series: SeriesRecord.ID?, in db: Database) throws
        -> Set<CollectionRecord.ID>
    {
        var frozen: Set<CollectionRecord.ID> = []

        for collection in try smart(in: db) {
            let resolution = try RuleResolver.resolve(collection.rule, in: db)

            guard collection.rule.isSupported, resolution.isComplete else {
                frozen.insert(collection.id)
                continue
            }

            try apply(collection, resolution: resolution, series: series, in: db)
        }

        return frozen
    }

    static func failing(in db: Database) throws -> [Failure] {
        try smart(in: db).compactMap { collection in
            let missing = try RuleResolver.resolve(collection.rule, in: db).missing
            let unsupported = !collection.rule.isSupported
            guard unsupported || !missing.isEmpty else { return nil }

            return Failure(
                id: collection.id, name: collection.name, missing: missing,
                unsupported: unsupported)
        }
    }

    struct Failure: Identifiable {
        let id: CollectionRecord.ID
        let name: String
        let missing: Set<RuleResolver.Key>
        let unsupported: Bool
    }

    private struct Smart {
        let id: CollectionRecord.ID
        let name: String
        let rule: Rule
    }

    private static func smart(in db: Database) throws -> [Smart] {
        try CollectionRecord
            .filter(CollectionRecord.Columns.rule != nil)
            .filter(CollectionRecord.Columns.ruleEnabled == true)
            .fetchAll(db)
            .compactMap { record in
                guard let id = record.id, let rule = Rule.decode(record.rule) else { return nil }
                return Smart(id: id, name: record.name, rule: rule)
            }
    }

    static func rebuild(_ id: CollectionRecord.ID, in db: Database) throws {
        guard let record = try CollectionRecord.fetchOne(db, key: id.rawValue),
            let rule = Rule.decode(record.rule), rule.isSupported
        else { return }

        _ =
            try SeriesCollectionRecord
            .filter(SeriesCollectionRecord.Columns.collectionId == id)
            .deleteAll(db)

        try insert(try matches(rule, series: nil, in: db), into: id, existing: [], in: db)
    }

    static func orphans(_ id: CollectionRecord.ID, in db: Database) throws -> Set<SeriesRecord.ID> {
        guard let record = try CollectionRecord.fetchOne(db, key: id.rawValue),
            let rule = Rule.decode(record.rule)
        else { return [] }

        let matched = try matches(rule, series: nil, in: db)

        let present =
            try SeriesCollectionRecord
            .filter(SeriesCollectionRecord.Columns.collectionId == id)
            .fetchAll(db)
            .map(\.seriesId)

        return Set(present).subtracting(matched)
    }
}

extension CollectionRules {
    static func matches(
        _ rule: Rule, series: SeriesRecord.ID?, asOf now: Date = .now, in db: Database
    ) throws -> Set<SeriesRecord.ID> {
        try matches(
            rule, resolution: try RuleResolver.resolve(rule, in: db), series: series, asOf: now,
            in: db)
    }

    static func matches(
        _ rule: Rule,
        resolution: RuleResolver.Resolution,
        series: SeriesRecord.ID?,
        asOf now: Date = .now,
        in db: Database
    ) throws -> Set<SeriesRecord.ID> {
        guard rule.isSupported else { return [] }

        let fragment = RulePredicate.build(rule, resolution: resolution, asOf: now)

        var sql = """
            SELECT s.id
            FROM \(SeriesRecord.databaseTableName) s
            """

        if fragment.joins.contains(.entry) {
            sql += """

                LEFT JOIN \(EntryView.databaseTableName) e
                  ON e.\(EntryView.Columns.seriesId.name) = s.id
                """
        }

        if fragment.joins.contains(.richful) {
            sql += """

                LEFT JOIN \(RichfulEntryView.databaseTableName) r
                  ON r.\(RichfulEntryView.Columns.seriesId.name) = s.id
                """
        }

        sql += """

            WHERE s.\(SeriesRecord.Columns.inLibrary.name) = 1
              AND (\(fragment.sql))
            """

        var arguments = fragment.arguments

        if let series {
            sql += "\n  AND s.id = ?"
            arguments += [series.rawValue]
        }

        let ids = try Int64.fetchAll(db, sql: sql, arguments: arguments)
        return Set(ids.map(SeriesRecord.ID.init(rawValue:)))
    }
}

extension CollectionRules {
    private static func apply(
        _ collection: Smart,
        resolution: RuleResolver.Resolution,
        series: SeriesRecord.ID?,
        in db: Database
    ) throws {
        let matched = try matches(
            collection.rule, resolution: resolution, series: series, in: db)

        let present =
            try SeriesCollectionRecord
            .filter(SeriesCollectionRecord.Columns.collectionId == collection.id)
            .fetchAll(db)
            .map(\.seriesId)

        try insert(matched, into: collection.id, existing: Set(present), in: db)
    }

    private static func insert(
        _ matched: Set<SeriesRecord.ID>,
        into collection: CollectionRecord.ID,
        existing: Set<SeriesRecord.ID>,
        in db: Database
    ) throws {
        for id in matched.subtracting(existing) {
            var link = SeriesCollectionRecord(
                id: nil,
                seriesId: id,
                collectionId: collection,
                order: 0
            )
            try link.insert(db)
        }
    }
}
