//
//  MangaDexSource+Details.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

extension MangaDexSource {
    func details(seriesSlug: String) async throws -> SeriesDetail {
        let items: [URLQueryItem] = [
            .init(name: "includes[]", value: "cover_art"),
            .init(name: "includes[]", value: "author"),
            .init(name: "includes[]", value: "artist"),
        ]

        async let listing = coverListing(for: seriesSlug)

        let response: MangaEnvelope = try await network.get(
            url: Self.url("manga/\(seriesSlug)", items))
        let entry = response.data
        let attributes = entry.attributes

        let names = attributes.altTitles.flatMap { $0.values }

        return SeriesDetail(
            slug: entry.id,
            title: Self.title(from: attributes.title, falling: attributes.altTitles),
            altTitles: Array(Set(names)).sorted(),
            synopsis: Self.text(from: attributes.description) ?? "",
            url: descriptor.baseURL.appendingPathComponent("title").appendingPathComponent(
                entry.id),
            classification: Self.classification(attributes.contentRating),
            publication: Self.publication(attributes.status),
            covers: Self.covers(
                from: await listing,
                for: entry,
                language: attributes.originalLanguage
            ),
            tags: attributes.tags.compactMap { Self.text(from: $0.attributes.name) },
            authors: entry.relationships
                .filter { $0.type == "author" || $0.type == "artist" }
                .compactMap { $0.attributes?.name }
        )
    }
}
