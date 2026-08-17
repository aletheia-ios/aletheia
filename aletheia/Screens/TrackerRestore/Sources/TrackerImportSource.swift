//
//  TrackerImportSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import Foundation

protocol TrackerImportSource: Sendable {
    var tracker: Tracker { get }
    func fetchLibrary() async throws -> [TrackerImportEntry]
}
