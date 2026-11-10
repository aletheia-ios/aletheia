//
//  BulkListingTracker.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import Foundation

protocol BulkListingTracker: TrackerService {
    func list(token: String) async throws -> [TrackerListEntry]
}
