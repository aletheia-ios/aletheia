//
//  MangaDexSource+Content.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

extension MangaDexSource {
    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        let response: AtHome = try await network.get(
            url: Self.url("at-home/server/\(chapterSlug)", []))

        guard let base = URL(string: response.baseUrl) else { throw URLError(.badServerResponse) }
        let directory =
            base
            .appendingPathComponent("data")
            .appendingPathComponent(response.chapter.hash)

        return response.chapter.data.enumerated().map { index, name in
            PageURL(index: index, url: directory.appendingPathComponent(name))
        }
    }
}
