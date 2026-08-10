//
//  AdultGate.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation
import GRDB

enum AdultGate {
    static func slugs(in registry: Compositor.Registry) -> [String] {
        guard !UserDefaults.standard.bool(forKey: Preferences.Key.bypassAdultSources) else {
            return []
        }
        return registry.sources.filter(\.descriptor.adultOnly).map(\.descriptor.slug)
    }

    static func excluded(slugs: [String], in db: Database) throws -> Set<Int64> {
        guard !slugs.isEmpty else { return [] }

        let marks = slugs.map { _ in "?" }.joined(separator: ", ")
        let sql = """
            SELECT DISTINCT o.\(OriginRecord.Columns.seriesId.name)
            FROM \(OriginRecord.databaseTableName) o
            JOIN \(SourceRecord.databaseTableName) s ON s.id = o.\(OriginRecord.Columns.sourceId.name)
            WHERE s.\(SourceRecord.Columns.slug.name) IN (\(marks))
            """
        return Set(try Int64.fetchAll(db, sql: sql, arguments: StatementArguments(slugs)))
    }
}
