//
//  MangaFireSource+Content.swift
//  aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import Foundation

extension MangaFireSource {
    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        let response: ChapterContentResponse = try await fetch("/api/chapters/\(chapterSlug)")

        return response.data.pages.enumerated().compactMap { index, page in
            URL(string: page.url).map {
                PageURL(
                    index: index,
                    url: $0,
                    size: page.width > 0 && page.height > 0
                        ? PageSize(width: page.width, height: page.height, exactness: .exact)
                        : nil
                )
            }
        }
    }

    private struct ChapterContentResponse: Decodable, Sendable {
        let data: Content

        struct Content: Decodable, Sendable {
            let pages: [Page]
        }
        struct Page: Decodable, Sendable {
            let url: String
            let width: Int
            let height: Int
        }
    }
}
