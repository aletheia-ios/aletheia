//
//  WeebCentralSource+Content.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import SwiftSoup

extension WeebCentralSource {
    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        var components = URLComponents(
            url: descriptor.baseURL
                .appendingPathComponent("chapters")
                .appendingPathComponent(chapterSlug)
                .appendingPathComponent("images"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [
            .init(name: "is_prev", value: "False"),
            .init(name: "reading_style", value: "long_strip"),
        ]

        guard let url = components.url else { throw URLError(.badURL) }

        let data = try await network.get(
            url: url, headers: ["Referer": descriptor.referer.absoluteString])
        let document = try SwiftSoup.parse(String(decoding: data, as: UTF8.self))

        return try document.select("img[src]").enumerated().compactMap { index, image in
            guard let source = URL(string: try image.attr("src")) else { return nil }
            return PageURL(index: index, url: source)
        }
    }
}
