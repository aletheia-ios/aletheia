//
//  RecommenderService.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import CryptoKit
import Foundation
import Tagged

struct Payload: Sendable, Equatable {
    var titles: [String] = []
    var tags: [String] = []
    var catalogId: CatalogID?
}

extension Payload {
    var fingerprint: String {
        var input = titles.joined(separator: "\u{1}")
        input += "\u{0}" + tags.joined(separator: "\u{1}")
        input += "\u{0}" + (catalogId.map { String($0.rawValue) } ?? "")

        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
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

    func recommend(
        _ payload: Payload,
        ceiling: ContentCeiling,
        formats: Set<CatalogFormat>,
        limit: Int
    ) async throws -> RecommendationSet
}

typealias Recommender = any RecommenderService
