//
//  Recommendation.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation
import Tagged

typealias CatalogID = Tagged<CatalogSeries, Int32>
enum CatalogSeries {}

struct Recommendation: Sendable, Identifiable, Hashable, Codable {
    let catalogId: CatalogID
    let row: Int

    let title: String
    let authors: [String]
    let artists: [String]
    let cover: URL?
    let synopsis: String?
    let tags: [String]

    let classification: Classification
    let publication: Publication
    let year: Int?
    let format: CatalogFormat
    let register: RegisterAxis

    let score: Float
    let confidence: Float
    let blocks: Blocks

    var id: CatalogID { catalogId }

    struct Blocks: Sendable, Hashable, Codable {
        let tag: Float
        let embedding: Float
        let era: Float
    }

    static func == (lhs: Recommendation, rhs: Recommendation) -> Bool {
        lhs.catalogId == rhs.catalogId
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(catalogId)
    }
}

enum Seed: Sendable {
    case linked(CatalogID, row: Int)
    case resolved(row: Int, matched: String, votes: Int)
    case projected(encoded: Int, dropped: Int)

    var row: Int? {
        switch self {
        case .linked(_, let row), .resolved(let row, _, _): row
        case .projected: nil
        }
    }
}

struct RecommendationSet: Sendable {
    let seed: Seed
    let seedCatalogId: CatalogID?
    let wTagEff: Float
    let used: Float
    let results: [Recommendation]
}
