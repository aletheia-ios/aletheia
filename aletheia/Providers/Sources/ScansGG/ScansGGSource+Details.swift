//
//  ScansGGSource+Details.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension ScansGGSource {
    func details(seriesSlug: String) async throws -> SeriesDetail {
        let row: SeriesDTO = try await get("series", [.init(name: "id", value: seriesSlug)])

        return SeriesDetail(
            slug: String(row.id),
            title: row.title,
            altTitles: row.alternativeTitles?.map(\.title).filter { !$0.isEmpty } ?? [],
            synopsis: row.summary ?? "",
            url: descriptor.baseURL.appendingPathComponent("series").appendingPathComponent(
                String(row.id)),
            classification: Self.classification(for: row),
            publication: Self.publication(row.status),
            covers: [Self.cover(row.cover)].compactMap { $0 },
            tags: row.tags.compactMap { Self.names[$0] },
            authors: ((row.author ?? []) + (row.artist ?? [])).filter { !$0.isEmpty }
        )
    }

    private static func classification(for row: SeriesDTO) -> Classification {
        let tags = Set(row.tags)
        let rating = row.contentRating ?? 1

        if rating >= 3 || !adult.isDisjoint(with: tags) { return .Explicit }
        if rating == 2 || !suggestive.isDisjoint(with: tags) { return .Suggestive }
        return tags.isEmpty ? .Unknown : .Safe
    }

    private static func publication(_ status: Int?) -> Publication {
        switch status {
        case 1: .Ongoing
        case 2: .Completed
        case 3, 6: .Hiatus
        case 4, 7: .Cancelled
        default: .Unknown
        }
    }
}
