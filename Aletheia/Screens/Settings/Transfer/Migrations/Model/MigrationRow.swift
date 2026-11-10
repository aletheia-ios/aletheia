//
//  MigrationRow.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation

struct MigrationRow<Entry: MigrationEntry>: Identifiable, Sendable {
    let entry: Entry
    var precheckMatched = false
    var covered = false
    var match: MigrationMatch = .idle
    var saving = false
    var outcome: MigrationOutcome?

    var id: Entry.ID { entry.id }

    var canSave: Bool {
        !precheckMatched && match.selected != nil && !saving && outcome == nil
    }

    var canSkip: Bool {
        guard !precheckMatched else { return false }

        if covered { return outcome == nil }

        switch outcome {
        case .failed, .cancelled: return true
        case .saved, .skipped: return false
        case nil: break
        }

        switch match {
        case .found, .notFound, .failed: return true
        case .idle, .searching: return false
        }
    }

    var isSettled: Bool {
        switch outcome {
        case .saved, .skipped: true
        case .failed, .cancelled, nil: false
        }
    }
}
