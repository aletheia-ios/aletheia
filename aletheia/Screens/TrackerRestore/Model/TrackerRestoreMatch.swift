//
//  TrackerRestoreMatch.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import Foundation

enum TrackerRestoreMatch: Equatable, Sendable {
    case idle
    case searching
    case found([TrackerRestoreCandidate], selected: TrackerRestoreCandidate?)
    case notFound
    case failed(String)

    var candidates: [TrackerRestoreCandidate] {
        if case let .found(candidates, _) = self { candidates } else { [] }
    }

    var selected: TrackerRestoreCandidate? {
        if case let .found(_, selected) = self { selected } else { nil }
    }
}
