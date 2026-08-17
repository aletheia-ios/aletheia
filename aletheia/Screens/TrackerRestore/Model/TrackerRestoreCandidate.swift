//
//  TrackerRestoreCandidate.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import Foundation

struct TrackerRestoreCandidate: Identifiable, Sendable, Hashable {
    let sourceSlug: String
    let stub: SeriesStub

    var id: String { "\(sourceSlug):\(stub.slug)" }
    var title: String { stub.title }
    var cover: URL? { stub.cover }
}
