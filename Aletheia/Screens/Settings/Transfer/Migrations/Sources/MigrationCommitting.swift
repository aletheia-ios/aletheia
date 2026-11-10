//
//  MigrationCommitting.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation

protocol MigrationCommitting<Entry>: Sendable {
    associatedtype Entry: MigrationEntry
    func commit(_ entry: Entry, candidate: MigrationCandidate) async -> MigrationOutcome
}
