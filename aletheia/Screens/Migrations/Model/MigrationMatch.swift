//
//  MigrationMatch.swift
//  aletheia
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
        if case let .found(candidates, _) = self { candidates } else { [] }
    }

    var selected: MigrationCandidate? {
        if case let .found(_, selected) = self { selected } else { nil }
    }
}
