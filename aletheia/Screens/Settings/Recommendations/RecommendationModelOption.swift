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
            assetRoot: "protostar-v1-2026.08",
            adapter: .v01
        ),
        RecommendationModelOption(
            packId: "orihime-v2",
            name: "Orihime",
            subtitle: "A richer blend - resolved titles only for now",
            assetRoot: "orihime-v2-2026.08",
            adapter: .orihime
        ),
    ]
}
