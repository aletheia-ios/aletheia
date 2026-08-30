//
//  MangaFireSource+Search.swift
//  aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import Foundation

extension MangaFireSource {
    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        let response: TitlesResponse = try await fetch("/api/titles", items(for: query))

        let adult = Self.stampsAdult(for: query, gateOpen: allowsAdult(for: query))

        let items = response.items.map { item in
            SeriesStub(
                slug: item.hid,
                title: item.title,
                cover: item.poster?.medium.flatMap { URL(string: $0) },
                adult: adult
            )
        }
        return SearchPage(items: items, next: response.meta.hasNext ? response.meta.page + 1 : nil)
    }

    private static let clean = ["safe", "suggestive", "erotica"]

    private static func stampsAdult(for query: SearchQuery, gateOpen: Bool) -> Bool {
        guard gateOpen else { return false }
        guard
            case .multiSelect(_, let included, _)? = query.filters.first(where: {
                $0.id == "content_rating"
            })
        else { return true }

        return included.contains("pornographic")
    }

    private func items(for query: SearchQuery) -> [URLQueryItem] {
        var items: [URLQueryItem] = [
            URLQueryItem(name: "page", value: String(max(1, query.page))),
            URLQueryItem(name: "limit", value: "50"),
        ]

        if !query.filters.contains(where: { $0.id == "content_rating" }) {
            let allowed = allowsAdult(for: query) ? Self.clean + ["pornographic"] : Self.clean
            items += allowed.map { URLQueryItem(name: "content_rating[]", value: $0) }
        }

        if let text = query.text, !text.isEmpty {
            items.append(URLQueryItem(name: "keyword", value: text))
        }

        let sort = resolvedSort(for: query).optionID
        let parts = sort.split(separator: ":", maxSplits: 1)
        if let key = parts.first {
            items.append(
                URLQueryItem(
                    name: "order[\(key)]", value: parts.count > 1 ? String(parts[1]) : "desc"))
        }

        for filter in query.filters {
            switch filter {
            case .number(let id, let value):
                items.append(URLQueryItem(name: id, value: String(value)))

            case .text(let id, let value):
                items.append(URLQueryItem(name: id, value: value))

            case .select(let id, let optionID):
                items.append(URLQueryItem(name: id, value: optionID))

            case .multiSelect(let id, let included, let excluded):
                if id == "genres" {
                    items += included.map { URLQueryItem(name: "genres_in[]", value: $0) }
                    items += excluded.map { URLQueryItem(name: "genres_ex[]", value: $0) }
                } else {
                    items += included.map { URLQueryItem(name: "\(id)[]", value: $0) }
                }
            }
        }

        return items
    }

    private struct TitlesResponse: Decodable, Sendable {
        let items: [Item]
        let meta: Meta

        struct Item: Decodable, Sendable {
            let hid: String
            let title: String
            let poster: Poster?
        }
        struct Meta: Decodable, Sendable {
            let page: Int
            let hasNext: Bool
        }
    }

    struct Poster: Decodable, Sendable {
        let small: String?
        let medium: String?
        let large: String?
    }
}
