//
//  ToonilySource+Search.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import SwiftSoup

extension ToonilySource {
    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        let gateOpen = allowsAdult(for: query)
        let (data, _) = try await requester.send(
            request(searchURL(for: query, gateOpen: gateOpen), mature: gateOpen), for: self)

        let document = try SwiftSoup.parse(String(decoding: data, as: UTF8.self))
        let stubs = try Self.stubs(from: document, adult: gateOpen)

        let noPosts = try !document.select(Selector.noResults).isEmpty()
        let exhausted = stubs.isEmpty || noPosts
        return SearchPage(items: stubs, next: exhausted ? nil : query.page + 1)
    }

    private func searchURL(for query: SearchQuery, gateOpen: Bool) -> URL {
        var items: [URLQueryItem] = [
            .init(name: "post_type", value: "wp-manga"),
            .init(name: "s", value: Self.sanitized(query.text)),
        ]

        let sort = resolvedSort(for: query)
        if sort.optionID != "relevance" {
            items.append(.init(name: "m_orderby", value: sort.optionID))
        }

        for filter in query.filters {
            switch filter {
            case .text(let id, let value) where !value.isEmpty:
                items.append(.init(name: id, value: value))
            case .multiSelect(let id, let included, _) where id == "genre":
                items.append(contentsOf: included.map { .init(name: "genre[]", value: $0) })
            case .multiSelect(let id, let included, _) where id == "status":
                items.append(contentsOf: included.map { .init(name: "status[]", value: $0) })
            case .select(_, "all") where filter.id == "op":
                items.append(.init(name: "op", value: "1"))
            default:
                break
            }
        }

        let adult: String =
            switch query.filters.first(where: { $0.id == "mature" }) {
            case .select(_, "only"): "1"
            case .select(_, "included"): ""
            default: gateOpen ? "" : "0"
            }
        items.append(.init(name: "adult", value: adult))

        var base = descriptor.baseURL
        if query.page > 1 {
            base = base.appendingPathComponent("page").appendingPathComponent(String(query.page))
        }
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        components.queryItems = items
        return components.url!
    }

    private static func stubs(from document: Document, adult: Bool) throws -> [SeriesStub] {
        try document.select(Selector.card).compactMap { card -> SeriesStub? in
            guard let link = try card.select(Selector.cardLink).first() else { return nil }

            let href = try link.attr("href")
            guard let slug = slug(from: href) else { return nil }

            let title = try link.text().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }

            let cover = try card.select("img").first().flatMap { try imageURL(from: $0) }

            return SeriesStub(
                slug: slug,
                title: title,
                cover: cover.map(fullResolution),
                adult: adult
            )
        }
    }

    static func slug(from href: String) -> String? {
        let parts = href.split(separator: "/")
        for marker in [Substring(seriesPath), "webtoon"] {
            if let index = parts.firstIndex(of: marker), parts.index(after: index) < parts.endIndex
            {
                return String(parts[parts.index(after: index)])
            }
        }
        return nil
    }

    private static func sanitized(_ text: String?) -> String {
        (text ?? "")
            .lowercased()
            .replacing(/[^a-z0-9]+/, with: " ")
            .trimmingCharacters(in: .whitespaces)
    }
}
