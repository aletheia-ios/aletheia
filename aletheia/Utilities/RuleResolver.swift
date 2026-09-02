//
//  RuleResolver.swift
//  aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import Foundation
import GRDB
import Tagged

enum RuleResolver {
    struct Key: Hashable {
        let reference: RuleField.Reference
        let name: String
    }

    struct Resolution {
        private(set) var ids: [Key: Int64] = [:]
        private(set) var missing: Set<Key> = []

        func id(for reference: RuleField.Reference, name: String) -> Int64? {
            ids[Key(reference: reference, name: name)]
        }

        var isComplete: Bool { missing.isEmpty }

        fileprivate mutating func record(_ key: Key, id: Int64?) {
            if let id {
                ids[key] = id
            } else {
                missing.insert(key)
            }
        }
    }

    static func resolve(_ rule: Rule, in db: Database) throws -> Resolution {
        var resolution = Resolution()

        for key in keys(in: rule) {
            resolution.record(key, id: try lookup(key, in: db))
        }

        return resolution
    }

    private static func keys(in rule: Rule) -> Set<Key> {
        switch rule {
        case .group(let group):
            return group.children.reduce(into: Set<Key>()) { $0.formUnion(keys(in: $1)) }

        case .condition(let condition):
            guard let reference = condition.field.reference,
                !condition.comparator.isNameMatch,
                case .reference(let name) = condition.value,
                !name.isEmpty
            else { return [] }

            return [Key(reference: reference, name: name)]
        }
    }

    private static func lookup(_ key: Key, in db: Database) throws -> Int64? {
        switch key.reference {
        case .tag:
            let tag =
                try TagRecord
                .filter(TagRecord.Columns.displayName == key.name)
                .fetchOne(db)

            return tag.flatMap { $0.canonicalId?.rawValue ?? $0.id?.rawValue }

        case .author:
            return
                try AuthorRecord
                .filter(AuthorRecord.Columns.name == key.name)
                .fetchOne(db)?
                .id?.rawValue

        case .scanlator:
            return
                try ScanlatorRecord
                .filter(ScanlatorRecord.Columns.name == key.name)
                .fetchOne(db)?
                .id?.rawValue

        case .source:
            return
                try SourceRecord
                .filter(SourceRecord.Columns.slug == key.name)
                .fetchOne(db)?
                .id?.rawValue

        case .collection:
            return
                try CollectionRecord
                .filter(CollectionRecord.Columns.name == key.name)
                .fetchOne(db)?
                .id?.rawValue
        }
    }
}
