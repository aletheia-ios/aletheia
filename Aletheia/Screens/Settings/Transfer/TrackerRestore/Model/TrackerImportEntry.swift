//
//  TrackerImportEntry.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import Foundation
import Tagged

struct TrackerImportEntry: MigrationEntry {
    let id: Int64
    let title: String
    let cover: URL?
    let progress: Int
    let remoteStatus: String
    let totalChapters: Int?

    var existingSeriesId: SeriesRecord.ID? { nil }

    var subtitle: String? {
        guard let totalChapters, totalChapters > 0 else {
            return progress > 0 ? "Chapter \(progress)" : nil
        }
        return "Chapter \(progress) of \(totalChapters)"
    }
}
