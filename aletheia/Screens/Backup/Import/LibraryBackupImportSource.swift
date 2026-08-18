//
//  LibraryBackupImportSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation

struct LibraryBackupImportSource: MigrationSource {
    let backup: LibraryBackup
    let registry: Compositor.Registry

    func fetch() async throws -> [LibraryBackupEntry] {
        backup.series.enumerated().map { index, entry in
            let primary = entry.origins.min { $0.priority < $1.priority }

            var resolvedCandidate: MigrationCandidate?
            if let primary, registry.source(slug: primary.sourceSlug) != nil {
                resolvedCandidate = MigrationCandidate(
                    sourceSlug: primary.sourceSlug,
                    stub: SeriesStub(slug: primary.seriesSlug, title: entry.preferredTitle, cover: nil)
                )
            }

            return LibraryBackupEntry(
                id: index,
                title: entry.preferredTitle,
                seriesEntry: entry,
                primaryOrigin: primary,
                resolvedCandidate: resolvedCandidate
            )
        }
    }
}
