//
//  MigrationMatch.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation

enum MigrationMatch: Equatable, Sendable {
    case idle
    case searching
    case found([MigrationCandidate], selected: MigrationCandidate?)
    case notFound
    case failed(String)

    var candidates: [MigrationCandidate] {
        if case .found(let candidates, _) = self { candidates } else { [] }
    }

    var selected: MigrationCandidate? {
        if case .found(_, let selected) = self { selected } else { nil }
    }

    var failure: String? {
        if case .failed(let reason) = self { reason } else { nil }
    }
}
