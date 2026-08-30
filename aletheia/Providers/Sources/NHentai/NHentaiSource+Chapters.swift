//
//  NHentaiSource+Chapters.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension NHentaiSource {
    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        let url = Self.url("galleries/\(seriesSlug)", [.init(name: "include", value: "tags")])
        let gallery: Gallery = try await get(url)

        return [
            ChapterEntry(
                slug: seriesSlug,
                title: "",
                number: 1,
                language: Self.language(from: gallery.tags),
                scanlator: "NHentai",
                url: URL(string: "https://nhentai.net/g/\(seriesSlug)/")!,
                publishedDate: Date(timeIntervalSince1970: TimeInterval(gallery.uploadDate ?? 0))
            )
        ]
    }
}
