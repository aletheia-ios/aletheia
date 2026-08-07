//
//  RevalidatingSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

protocol RevalidatingSource: SourceService {
    func chapters(seriesSlug: String, stored: Int) async throws -> ChapterRevalidation
}

enum ChapterRevalidation: Sendable {
    case unchanged
    case changed([ChapterEntry])

    var summary: String {
        switch self {
        case .unchanged: "reported no change"
        case let .changed(entries): "fetched \(entries.count) chapter(s)"
        }
    }
}
