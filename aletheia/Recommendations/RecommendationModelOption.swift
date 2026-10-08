//
//  RecommendationModelOption.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation

struct RecommendationModelOption: DownloadableModel, Identifiable, Hashable {
    let packId: String
    let name: String
    let subtitle: String
    let manifest: URL
    let package: String

    var id: String { packId }
    var contract: String { V3Pack.contract }
    var folder: String { "RecommendationModels/\(packId)" }

    static let all: [RecommendationModelOption] = [
        RecommendationModelOption(
            packId: "v3",
            name: "v3",
            subtitle: "Title matching, with scoring for unlisted series",
            manifest: URL(string: "https://assets.aletheia.moe/models/v3/manifest.json")!,
            package: "v3.mlpackage"
        ),
        RecommendationModelOption(
            packId: "v3.5",
            name: "v3.5",
            subtitle: "Like v3, with fewer picks from a different setting",
            manifest: URL(string: "https://assets.aletheia.moe/models/v3.5/manifest.json")!,
            package: "v3.5.mlpackage"
        ),
    ]
}
