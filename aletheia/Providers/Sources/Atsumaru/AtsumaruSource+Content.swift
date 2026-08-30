//
//  AtsumaruSource+Content.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension AtsumaruSource {
    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        let response: ReadChapter = try await fetch(
            Self.api(
                "read/chapter",
                [
                    .init(name: "mangaId", value: seriesSlug),
                    .init(name: "chapterId", value: chapterSlug),
                ]))

        guard !response.readChapter.pages.isEmpty else { throw SourceError.noPages }

        return response.readChapter.pages.compactMap { page in
            guard let url = Self.asset(page.image) else { return nil }
            return PageURL(
                index: page.number,
                url: url,
                size: page.width.flatMap { width in
                    page.height.map { PageSize(width: width, height: $0, exactness: .exact) }
                }
            )
        }
    }
}
