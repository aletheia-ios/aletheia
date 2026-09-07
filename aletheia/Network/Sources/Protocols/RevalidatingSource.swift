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

enum ChapterRevalidation: Decodable, Sendable {
    case unchanged
    case changed([ChapterEntry])

    var summary: String {
        switch self {
        case .unchanged: "reported no change"
        case .changed(let entries): "fetched \(entries.count) chapter(s)"
        }
    }

    private enum CodingKeys: String, CodingKey {
        case kind, entries
    }

    private enum Kind: String, Decodable {
        case unchanged, changed
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .unchanged:
            self = .unchanged
        case .changed:
            self = .changed(try container.decode([ChapterEntry].self, forKey: .entries))
        }
    }
}
