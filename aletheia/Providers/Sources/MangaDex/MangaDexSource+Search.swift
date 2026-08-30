//
//  MangaDexSource+Search.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

extension MangaDexSource {
    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        let offset = max(0, query.page - 1) * Self.limit
        var items: [URLQueryItem] = [
            .init(name: "limit", value: String(Self.limit)),
            .init(name: "offset", value: String(offset)),
            .init(name: "includes[]", value: "cover_art"),
            .init(name: "hasAvailableChapters", value: "true"),
        ]

        if let text = query.text, !text.isEmpty {
            items.append(.init(name: "title", value: text))
        }

        items += Self.parameters(for: query.filters)
        items += Self.ratings(for: query, gateOpen: allowsAdult(for: query))

        let sort = resolvedSort(for: query).optionID
        let usable =
            (sort == "relevance:desc" && (query.text ?? "").isEmpty) ? "followedCount:desc" : sort
        items += Self.order(usable)

        let response: MangaList = try await network.get(url: Self.url("manga", items))
        let stubs = response.data.compactMap(Self.stub)
        let seen = response.offset + response.data.count

        return SearchPage(items: stubs, next: seen < response.total ? query.page + 1 : nil)
    }

    private static func ratings(for query: SearchQuery, gateOpen: Bool) -> [URLQueryItem] {
        guard !query.filters.contains(where: { $0.id == "contentRating" }) else { return [] }

        let allowed = gateOpen ? clean + ["pornographic"] : clean
        return allowed.map { .init(name: "contentRating[]", value: $0) }
    }

    private static let clean = ["safe", "suggestive", "erotica"]

    private static func stub(from entry: Manga) -> SeriesStub? {
        SeriesStub(
            slug: entry.id,
            title: title(from: entry.attributes.title, falling: entry.attributes.altTitles),
            cover: cover(for: entry),
            adult: entry.attributes.contentRating == "pornographic"
        )
    }
}
