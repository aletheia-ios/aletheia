//
//  TrackerService.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation

protocol TrackerService: Sendable {
    var tracker: Tracker { get }

    func viewer(token: String) async throws -> TrackerViewer
    func search(_ query: String, adult: Bool, token: String) async throws -> [TrackerCandidate]
    func entry(remoteId: Int64, token: String) async throws -> TrackerEntry
    func save(_ update: TrackerUpdate, token: String) async throws -> TrackerEntry
    func delete(_ entry: TrackerEntry, token: String) async throws
}
