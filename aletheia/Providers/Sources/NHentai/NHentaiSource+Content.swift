//
//  NHentaiSource+Content.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension NHentaiSource {
    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        let url = Self.url("galleries/\(seriesSlug)", [.init(name: "include", value: "images")])
        let gallery: Gallery = try await get(url)

        return (gallery.pages ?? []).map { page in
            PageURL(
                index: page.number - 1,
                url: Self.images.appendingPathComponent(page.path),
                size: page.width > 0 && page.height > 0
                    ? PageSize(width: page.width, height: page.height, exactness: .exact)
                    : nil
            )
        }
    }
}
