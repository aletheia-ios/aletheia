//
//  RecommendationModelOption.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import Foundation

struct RecommendationModelOption: Identifiable, Sendable {
    let packId: String
    let name: String
    let subtitle: String
    let assetRoot: String

    var id: String { packId }

    static let all: [RecommendationModelOption] = [
        RecommendationModelOption(
            packId: "protostar-1-0-0",
            name: "Protostar",
            subtitle: "The current recommendation model",
            assetRoot: "protostar-1-0-0-2026.08"
        ),
        RecommendationModelOption(
            packId: "orihime-2-0-0",
            name: "Orihime",
            subtitle: "Not wired to a recommender yet - for pack testing only",
            assetRoot: "orihime-2-0-0-2026.08"
        ),
    ]
}
