//
//  RecommenderService.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

struct Payload: Sendable, Equatable {
    var titles: [String] = []
    var tags: [String] = []
    var catalogId: CatalogID?
}

struct RecommenderDescriptor: Sendable, Hashable {
    let slug: String
    let name: String
    let formatVersion: Int
    let titleCount: Int
    let encodesText: Bool
    let hasMetadata: Bool
}

protocol RecommenderService: Sendable {
    var descriptor: RecommenderDescriptor { get async }

    func warm() async

    func recommend(_ payload: Payload,
                   ceiling: ContentCeiling,
                   formats: Set<CatalogFormat>,
                   limit: Int) async throws -> RecommendationSet
}

typealias Recommender = any RecommenderService
