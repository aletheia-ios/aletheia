//
//  RecommendationModelOption.swift
//  Aletheia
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
    let contract: String

    var id: String { packId }
    var folder: String { "RecommendationModels/\(packId)" }

    static let all: [RecommendationModelOption] = [
        RecommendationModelOption(
            packId: "v3",
            name: "v3",
            subtitle: "Finds similar series, even ones outside its catalogue",
            manifest: URL(string: "https://assets.aletheia.moe/models/v3/manifest.json")!,
            package: "v3.mlpackage",
            contract: V3Pack.contract
        ),
        RecommendationModelOption(
            packId: "v3.5",
            name: "v3.5",
            subtitle: "Like v3, with fewer picks from a different setting",
            manifest: URL(string: "https://assets.aletheia.moe/models/v3.5/manifest.json")!,
            package: "v3.5.mlpackage",
            contract: V3Pack.contract
        ),
        RecommendationModelOption(
            packId: "v4",
            name: "v4",
            subtitle: "The newest catalogue, with picks closest in tone",
            manifest: URL(string: "https://assets.aletheia.moe/models/v4/manifest.json")!,
            package: "v4.mlpackage",
            contract: V4Pack.contract
        ),
    ]

    func pack() -> any RecommenderPack {
        contract == V4Pack.contract ? V4Pack(option: self) : V3Pack(option: self)
    }
}
