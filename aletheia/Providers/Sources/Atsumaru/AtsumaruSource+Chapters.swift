//
//  AtsumaruSource+Chapters.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension AtsumaruSource {
    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        async let listing: ChapterList = fetch(
            Self.api(
                "manga/allChapters",
                [
                    .init(name: "mangaId", value: seriesSlug)
                ]))
        async let page: MangaPage = fetch(
            Self.api(
                "manga/page",
                [
                    .init(name: "id", value: seriesSlug)
                ]))

        let (chapters, scanlators) = try await (listing.chapters, page.mangaPage.scanlators)
        let names = Dictionary(
            scanlators.map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first }
        )

        return chapters.map { chapter in
            ChapterEntry(
                slug: chapter.id,
                title: chapter.title ?? "",
                number: chapter.number ?? 0,
                language: .english,
                scanlator: chapter.scanlationMangaId.flatMap { names[$0] } ?? descriptor.name,
                url: descriptor.baseURL
                    .appendingPathComponent("manga")
                    .appendingPathComponent(seriesSlug)
                    .appendingPathComponent(chapter.id),
                publishedDate: chapter.createdAt.map { Date(timeIntervalSince1970: $0 / 1000) }
                    ?? .distantPast
            )
        }
    }
}
