//
//  SourceRecord+Reconcile.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/9/2026.
//

import Foundation
import GRDB

extension SourceRecord {
    static func reconcile(
        with sources: [SourceRecord], scope: ((SourceRecord) -> Bool)? = nil,
        in db: Database
    ) throws {
        let incoming = Dictionary(
            sources.map { ($0.slug, $0) }, uniquingKeysWith: { first, _ in first })
        let existing = try SourceRecord.fetchAll(db).filter { scope?($0) ?? true }
        let existingBySlug = Dictionary(
            existing.map { ($0.slug, $0) }, uniquingKeysWith: { first, _ in first })

        for row in existing where incoming[row.slug] == nil {
            guard row.installed else { continue }
            var uninstalled = row
            uninstalled.installed = false
            try uninstalled.update(db)
        }

        for source in sources {
            if var current = existingBySlug[source.slug] {
                _ = try current.updateChanges(db) {
                    $0.name = source.name
                    $0.hash = source.hash
                    $0.baseURL = source.baseURL
                    $0.referer = source.referer
                    $0.version = source.version
                    $0.contractVersion = source.contractVersion
                    $0.adult = source.adult
                    $0.listURL = source.listURL
                    $0.installedDate = source.installedDate
                    $0.packagePath = source.packagePath
                    $0.packageName = source.packageName
                    $0.lang = source.lang
                    $0.extensionVersionCode = source.extensionVersionCode
                    $0.installed = true
                }
            } else {
                var new = source
                try new.insert(db)
            }
        }
    }
}
