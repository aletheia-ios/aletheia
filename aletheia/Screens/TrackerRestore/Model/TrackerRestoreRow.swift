//
//  TrackerRestoreRow.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import Foundation

struct TrackerRestoreRow: Identifiable, Sendable {
    let entry: TrackerImportEntry
    var alreadyLinked = false
    var match: TrackerRestoreMatch = .idle
    var saving = false
    var outcome: TrackerRestoreOutcome?

    var id: Int64 { entry.id }

    var canSave: Bool {
        !alreadyLinked && match.selected != nil && !saving && outcome == nil
    }

    var canSkip: Bool {
        guard !alreadyLinked else { return false }

        switch outcome {
        case .failed, .cancelled: return true
        case .saved, .skipped: return false
        case nil: break
        }

        switch match {
        case .notFound, .failed: return true
        case .idle, .searching, .found: return false
        }
    }

    var isSettled: Bool {
        switch outcome {
        case .saved, .skipped: true
        case .failed, .cancelled, nil: false
        }
    }
}
