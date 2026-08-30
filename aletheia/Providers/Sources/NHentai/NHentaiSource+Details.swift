//
//  NHentaiSource+Details.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension NHentaiSource {
    func details(seriesSlug: String) async throws -> SeriesDetail {
        let url = Self.url(
            "galleries/\(seriesSlug)", [.init(name: "include", value: "images,tags")])
        let request = URLRequest(url: url)
        let (data, response) = try await requester.send(request, for: self)

        if response.statusCode == 404 {
            AppLog.shared.log(
                "[nhentai] gallery \(seriesSlug) 404 on API - falling back to metadata archive (no pages, not readable)",
                level: .warning,
                category: "source"
            )
            return try await archived(seriesSlug)
        }

        let gallery = try JSONDecoder().decode(Gallery.self, from: data)
        return Self.detail(from: gallery)
    }

    func archived(_ seriesSlug: String) async throws -> SeriesDetail {
        let shard = String(format: "%02d", (Int(seriesSlug) ?? 0) % 100)
        let url = Self.archive
            .appendingPathComponent("archive")
            .appendingPathComponent(shard)
            .appendingPathComponent("\(seriesSlug).json")

        let data: Data = try await network.get(url: url)
        let entry = try JSONDecoder().decode(Archived.self, from: data)
        return Self.detail(from: entry)
    }
}
