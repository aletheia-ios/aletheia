//
//  AtsumaruSource+Search.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension AtsumaruSource {
    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        if query.route == "recentlyUpdated" {
            return try await recentlyUpdated(page: query.page)
        }

        let response: Documents<Stub> = try await fetch(
            Self.searchURL(
                query, sort: resolvedSort(for: query), fields: Self.stubFields,
                gateOpen: allowsAdult(for: query))
        )

        let seen = query.page * Self.window
        return SearchPage(
            items: response.hits.map { Self.stub(from: $0.document) },
            next: seen < response.found ? query.page + 1 : nil
        )
    }

    func recentlyUpdated(page: Int) async throws -> SearchPage<SeriesStub> {
        let response: HomeShelf = try await fetch(
            Self.api(
                "infinite/recentlyUpdated",
                [
                    .init(name: "page", value: String(max(0, page - 1))),
                    .init(name: "types", value: Self.shelfTypes),
                ]))

        let comics = response.items.filter { $0.medium != Self.novelMedium }
        return SearchPage(
            items: comics.map { item in
                SeriesStub(
                    slug: item.id,
                    title: item.title,
                    cover: Self.poster(item.mediumImage ?? item.image),
                    adult: item.isAdult ?? false
                )
            },
            next: response.items.count == Self.shelfWindow ? page + 1 : nil
        )
    }

    private static func stub(from document: Stub) -> SeriesStub {
        SeriesStub(
            slug: document.id,
            title: document.title,
            cover: poster(document.posterMedium ?? document.poster),
            adult: document.mbContentRating.map { $0 == pornographic } ?? (document.isAdult == true)
        )
    }
}
