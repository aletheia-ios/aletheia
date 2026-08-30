//
//  AtsumaruSource+Details.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension AtsumaruSource {
    func details(seriesSlug: String) async throws -> SeriesDetail {
        let response: Documents<Detail> = try await fetch(
            Self.documentURL(id: seriesSlug)
        )
        guard let document = response.hits.first?.document else {
            throw URLError(.badServerResponse)
        }

        return SeriesDetail(
            slug: document.id,
            title: document.title,
            altTitles: document.otherNames ?? [],
            synopsis: document.synopsis ?? "",
            url: descriptor.baseURL
                .appendingPathComponent("manga")
                .appendingPathComponent(document.id),
            classification: Self.classification(document),
            publication: Self.publication(document.status),
            covers: [Self.poster(document.poster), Self.poster(document.posterMedium)]
                .compactMap { $0 },
            tags: document.tags ?? [],
            authors: await authors(for: document, seriesSlug: seriesSlug)
        )
    }

    private func authors(for document: Detail, seriesSlug: String) async -> [String] {
        if let authors = document.authors, !authors.isEmpty { return authors }

        let page: MangaPage? = try? await fetch(
            Self.api("manga/page", [.init(name: "id", value: seriesSlug)])
        )
        return page?.mangaPage.authors?.map(\.name) ?? []
    }

    static func classification(_ document: Detail) -> Classification {
        switch document.mbContentRating {
        case "Safe": .Safe
        case "Suggestive": .Suggestive
        case "Erotica", "Pornographic": .Explicit
        default: document.isAdult == true ? .Explicit : .Unknown
        }
    }

    private static func publication(_ status: String?) -> Publication {
        switch status {
        case "Ongoing": .Ongoing
        case "Completed": .Completed
        case "Hiatus": .Hiatus
        case "Canceled": .Cancelled
        default: .Unknown
        }
    }
}
