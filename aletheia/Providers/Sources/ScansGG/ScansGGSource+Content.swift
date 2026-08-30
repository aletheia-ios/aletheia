//
//  ScansGGSource+Content.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension ScansGGSource {
    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        let response: NavigationDTO = try await get(
            "chapter-navigation",
            [
                .init(name: "series_id", value: seriesSlug),
                .init(name: "chapter_id", value: chapterSlug),
            ])

        return response.chapter.pages
            .sorted { $0.position < $1.position }
            .enumerated()
            .compactMap { index, page in
                guard let url = Self.page(chapter: chapterSlug, path: page.path) else { return nil }
                return PageURL(index: index, url: url)
            }
    }
}
