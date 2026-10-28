//
//  MigrationStubs.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 28/10/2026.
//

import Foundation
@testable import aletheia

struct FixedMigrationSource: MigrationSource {
    let entries: [SourceMigrationEntry]

    func fetch() async throws -> [SourceMigrationEntry] { entries }
}

actor HookedMigrationCommitter: MigrationCommitting {
    private var onCommit: (@Sendable () -> Void)?
    private(set) var committed: [String] = []

    func setOnCommit(_ hook: @escaping @Sendable () -> Void) {
        onCommit = hook
    }

    func commit(_ entry: SourceMigrationEntry, candidate: MigrationCandidate) async
        -> MigrationOutcome
    {
        committed.append(entry.title)
        onCommit?()
        return .saved
    }
}
