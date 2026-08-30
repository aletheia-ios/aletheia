//
//  WeebCentralSource+Search.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import SwiftSoup

extension WeebCentralSource {
    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        var items: [URLQueryItem] = [
            .init(name: "display_mode", value: Self.display),
            .init(name: "offset", value: String(max(0, query.page - 1) * Self.window)),
        ]

        if let text = query.text, !text.isEmpty {
            items.append(.init(name: "text", value: text))
        }

        let sort = resolvedSort(for: query)
        let (field, order) = Self.split(sort.optionID)
        items.append(.init(name: "sort", value: field))
        items.append(.init(name: "order", value: order))

        items += Self.parameters(for: query.filters)
        items += Self.defaults(missing: query.filters)
        items += Self.adultDefault(missing: query.filters)

        var components = URLComponents(
            url: descriptor.baseURL.appendingPathComponent("search/data"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = items

        guard let url = components.url else { throw URLError(.badURL) }

        let data = try await network.get(
            url: url, headers: ["Referer": descriptor.referer.absoluteString])
        let stubs = try Self.stubs(
            from: String(decoding: data, as: UTF8.self),
            adult: allowsAdult(for: query))

        return SearchPage(items: stubs, next: stubs.count == Self.window ? query.page + 1 : nil)
    }

    private static func stubs(from html: String, adult: Bool) throws -> [SeriesStub] {
        let document = try SwiftSoup.parse(html)

        return try document.select(Selector.card).compactMap { card -> SeriesStub? in
            guard let link = try card.select(Selector.title).first() else { return nil }

            let href = try link.attr("href")
            guard let slug = identifier(from: href) else { return nil }

            let title = try link.text().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }

            return SeriesStub(
                slug: slug,
                title: title,
                cover: cover(for: slug),
                adult: adult
            )
        }
    }

    static func cover(for slug: String) -> URL? {
        URL(string: "https://temp.compsci88.com/cover/normal/\(slug).webp")
    }

    static func strippingSiteSuffix(_ title: String) -> String {
        title
            .replacing(/\s*\|\s*Weeb\s?Central\s*$/.ignoresCase(), with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func identifier(from href: String) -> String? {
        let parts = href.split(separator: "/")
        guard let index = parts.firstIndex(of: "series"), parts.index(after: index) < parts.endIndex
        else {
            return nil
        }
        return String(parts[parts.index(after: index)])
    }
}

extension WeebCentralSource {
    private static func split(_ optionID: String) -> (field: String, order: String) {
        let parts = optionID.components(separatedBy: "|")
        guard parts.count == 2 else { return (optionID, "Descending") }
        return (parts[0], parts[1])
    }

    private static func parameters(for filters: [FilterSelection]) -> [URLQueryItem] {
        filters.flatMap { filter -> [URLQueryItem] in
            switch filter {
            case .multiSelect(let id, let included, let excluded) where !excluded.isEmpty:
                let opposite = id.replacingOccurrences(of: "included_", with: "excluded_")
                return included.map { .init(name: id, value: $0) }
                    + excluded.map { .init(name: opposite, value: $0) }

            case .multiSelect(let id, let included, _):
                return included.map { .init(name: id, value: $0) }
            case .select(let id, let optionID):
                return [.init(name: id, value: optionID)]
            case .text(let id, let value):
                return value.isEmpty ? [] : [.init(name: id, value: value)]
            case .number(let id, let value):
                return [.init(name: id, value: String(value))]
            }
        }
    }

    private static func defaults(missing filters: [FilterSelection]) -> [URLQueryItem] {
        let chosen = Set(filters.map(\.id))
        return ["official", "anime"]
            .filter { !chosen.contains($0) }
            .map { .init(name: $0, value: "Any") }
    }

    private static func adultDefault(missing filters: [FilterSelection]) -> [URLQueryItem] {
        guard !filters.contains(where: { $0.id == "adult" }) else { return [] }
        return [.init(name: "adult", value: "False")]
    }
}
