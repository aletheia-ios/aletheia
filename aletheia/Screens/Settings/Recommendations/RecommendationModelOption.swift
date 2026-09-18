//
//  RecommendationModelOption.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import Foundation

enum RecommendationAdapter: Sendable {
    case v01
    case orihime
}

struct RecommendationModelOption: Identifiable, Sendable {
    let packId: String
    let name: String
    let subtitle: String
    let assetRoot: String
    let adapter: RecommendationAdapter

    var id: String { packId }

    static let all: [RecommendationModelOption] = [
        RecommendationModelOption(
            packId: "protostar-v1",
            name: "Protostar",
            subtitle: "The current recommendation model",
            assetRoot: "protostar-v1",
            adapter: .v01
        ),
        RecommendationModelOption(
            packId: "orihime-v2",
            name: "Orihime",
            subtitle: "A richer blend with on-device title matching",
            assetRoot: "orihime-v2",
            adapter: .orihime
        ),
    ]
}
