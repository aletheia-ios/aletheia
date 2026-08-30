//
//  MangaDexSource+Chapters.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

extension MangaDexSource {
    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        guard case .changed(let entries) = try await walk(seriesSlug, stored: nil) else {
            return []
        }
        return entries
    }

    func chapters(seriesSlug: String, stored: Int) async throws -> ChapterRevalidation {
        try await walk(seriesSlug, stored: stored)
    }

    private func walk(_ seriesSlug: String, stored: Int?) async throws -> ChapterRevalidation {
        var entries: [ChapterEntry] = []
        var offset = 0

        for _ in 0..<Self.feedCap {
            var items: [URLQueryItem] = [
                .init(name: "limit", value: String(Self.feedLimit)),
                .init(name: "offset", value: String(offset)),
                .init(name: "includes[]", value: "scanlation_group"),
                .init(name: "order[chapter]", value: "asc"),
            ]
            items += descriptor.languages.map {
                .init(name: "translatedLanguage[]", value: $0.rawValue)
            }
            items += ["safe", "suggestive", "erotica", "pornographic"].map {
                .init(name: "contentRating[]", value: $0)
            }

            let response: ChapterList = try await network.get(
                url: Self.url("manga/\(seriesSlug)/feed", items))

            if offset == 0, let stored, response.total == stored { return .unchanged }

            entries += response.data.compactMap(Self.entry)
            offset += response.data.count

            if response.data.isEmpty || offset >= response.total { break }
        }

        return .changed(entries)
    }

    static func entry(from chapter: Chapter) -> ChapterEntry? {
        let attributes = chapter.attributes

        guard attributes.externalUrl == nil else { return nil }
        guard let language = attributes.translatedLanguage.flatMap(LanguageCode.init) else {
            return nil
        }

        let scanlator = chapter.relationships
            .first { $0.type == "scanlation_group" }?
            .attributes?.name

        return ChapterEntry(
            slug: chapter.id,
            title: attributes.title ?? "",
            number: attributes.chapter.flatMap(Double.init) ?? 0,
            language: language,
            scanlator: scanlator ?? "Unknown",
            url: URL(string: "https://mangadex.org/chapter/\(chapter.id)")!,
            publishedDate: date(from: attributes.publishAt)
        )
    }
}
