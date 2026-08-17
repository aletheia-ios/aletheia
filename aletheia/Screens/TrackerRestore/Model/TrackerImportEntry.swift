//
//  TrackerImportEntry.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import Foundation

struct TrackerImportEntry: Identifiable, Sendable, Hashable {
    let id: Int64
    let title: String
    let cover: URL?
    let progress: Int
    let remoteStatus: String
    let totalChapters: Int?
}
