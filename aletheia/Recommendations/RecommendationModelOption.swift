//
//  RecommendationModelOption.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation

struct RecommendationModelOption: Identifiable, Sendable, Hashable {
    let packId: String
    let name: String
    let subtitle: String
    let manifest: URL
    let package: String

    var id: String { packId }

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

    func packageURL() throws -> URL {
        guard let installed = ModelDownloader.installed(self) else {
            throw RecommenderError.unavailable
        }
        return installed.package
    }

    func directory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true)
        var directory = base.appending(
            path: "RecommendationModels/\(packId)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory
    }
}
