//
//  ToonilySource+Content.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import SwiftSoup

extension ToonilySource {
    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        var components = URLComponents(
            url: seriesURL(seriesSlug).appendingPathComponent(chapterSlug),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [.init(name: "style", value: "list")]

        guard let url = components.url else { throw URLError(.badURL) }

        let (data, _) = try await requester.send(request(url, mature: true), for: self)
        let document = try SwiftSoup.parse(String(decoding: data, as: UTF8.self))

        guard try document.select(Selector.protector).isEmpty() else {
            throw URLError(.cannotParseResponse)
        }

        return try document.select(Selector.pageImage).enumerated().compactMap { index, image in
            try Self.imageURL(from: image).map { PageURL(index: index, url: $0) }
        }
    }
}
