//
//  SourceMigrationEntry.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation
import Tagged

struct SourceMigrationEntry: MigrationEntry {
    let id: OriginRecord.ID
    let seriesId: SeriesRecord.ID
    let title: String
    let cover: URL?
    var chapterCount: Int = 0
    var attachedSourceSlugs: Set<String> = []
    var coverSourceID: Int64? = nil

    var existingSeriesId: SeriesRecord.ID? { seriesId }

    var subtitle: String? {
        switch chapterCount {
        case 0: nil
        case 1: "1 chapter"
        default: "\(chapterCount) chapters"
        }
    }
}

enum OriginMigrationMode: String, CaseIterable, Identifiable {
    case migrate
    case copy

    var id: String { rawValue }

    var label: String {
        switch self {
        case .migrate: "Move"
        case .copy: "Copy"
        }
    }

    var progressLabel: String {
        switch self {
        case .migrate: "Moving"
        case .copy: "Copying"
        }
    }

    var savedLabel: String {
        switch self {
        case .migrate: "Moved"
        case .copy: "Copied"
        }
    }

    var summary: String {
        switch self {
        case .migrate: "Move to the new source and remove the old one."
        case .copy: "Add the new source and keep the old one as a fallback."
        }
    }
}
