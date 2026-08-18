//
//  LibraryBackupEntry.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation
import Tagged

struct LibraryBackupEntry: MigrationEntry {
    let id: Int
    let title: String
    var cover: URL? { nil }
    var existingSeriesId: SeriesRecord.ID? { nil }

    let seriesEntry: LibraryBackup.SeriesEntry
    let primaryOrigin: LibraryBackup.SeriesEntry.OriginEntry?
    let resolvedCandidate: MigrationCandidate?

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
