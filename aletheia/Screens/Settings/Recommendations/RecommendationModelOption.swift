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
            packId: "protostar-1-0-0",
            name: "Protostar",
            subtitle: "The current recommendation model",
            assetRoot: "protostar-1-0-0-2026.08",
            adapter: .v01
        ),
        RecommendationModelOption(
            packId: "orihime-2-0-0",
            name: "Orihime",
            subtitle: "A richer blend - resolved titles only for now",
            assetRoot: "orihime-2-0-0-2026.08",
            adapter: .orihime
        ),
    ]
}
