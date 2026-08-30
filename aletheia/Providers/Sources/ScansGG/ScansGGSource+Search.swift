//
//  ScansGGSource+Search.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension ScansGGSource {
    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        switch Route(query.route) {
        case .popular(let window): try await popular(window, gate: query)
        case .latest: try await latest(page: query.page, gate: query)
        case .none: try await browse(query)
        }
    }

    private enum Route {
        case popular(String)
        case latest
        case none

        init(_ raw: String?) {
            guard let raw else {
                self = .none
                return
            }
            if raw == "latest" {
                self = .latest
                return
            }
            if raw.hasPrefix("popular:") {
                self = .popular(String(raw.dropFirst(8)))
                return
            }
            self = .none
        }
    }

    private func browse(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        var items: [URLQueryItem] = [
            .init(name: "limit", value: String(Self.limit)),
            .init(name: "offset", value: String(max(0, query.page - 1) * Self.limit)),
        ]

        if let text = query.text, !text.isEmpty {
            items.append(.init(name: "q", value: text))
        }

        items += Self.parameters(for: query.filters)
        items.append(Self.exclusions(for: query, gateOpen: allowsAdult(for: query)))

        let rows: [SeriesDTO] = try await get("series", items)
        return SearchPage(
            items: rows.map(Self.stub), next: rows.count == Self.limit ? query.page + 1 : nil)
    }

    private func popular(_ window: String, gate: SearchQuery) async throws -> SearchPage<SeriesStub>
    {
        let items: [URLQueryItem] = [
            .init(name: "popular", value: window),
            .init(name: "limit", value: String(Self.shelfLimit)),
            Self.exclusions(for: gate, gateOpen: allowsAdult(for: gate)),
        ]

        let rows: [SeriesDTO] = try await get("series", items)
        return SearchPage(items: rows.map(Self.stub), next: nil)
    }

    private func latest(page: Int, gate: SearchQuery) async throws -> SearchPage<SeriesStub> {
        let items: [URLQueryItem] = [
            .init(name: "sort", value: "date"),
            .init(name: "page", value: String(max(1, page))),
            .init(name: "limit", value: String(Self.shelfFetch)),
            .init(name: "chapters", value: "true"),
            .init(name: "series_details", value: "true"),
        ]

        let rows: [SeriesDTO] = try await get("chapters", items)
        let more = rows.count == Self.shelfFetch

        let allowed = allowsAdult(for: gate)
        let kept = allowed ? rows : rows.filter { Self.adult.isDisjoint(with: $0.tags) }

        return SearchPage(
            items: kept.prefix(Self.shelfLimit).map(Self.stub), next: more ? page + 1 : nil)
    }

    private static func parameters(for filters: [FilterSelection]) -> [URLQueryItem] {
        filters.compactMap { selection in
            switch selection {
            case .multiSelect(let id, let included, _) where !included.isEmpty:
                return .init(name: id, value: array(included))
            case .select(let id, let optionID):
                return .init(name: id, value: array([optionID]))
            case .multiSelect, .text, .number:
                return nil
            }
        }
    }

    private static func exclusions(for query: SearchQuery, gateOpen: Bool) -> URLQueryItem {
        var ids: Set<Int> = gateOpen ? [] : adult

        for case .multiSelect(let id, _, let excluded) in query.filters where id == "q_tags" {
            ids.formUnion(excluded.compactMap(Int.init))
        }

        return .init(name: "excluded_tags", value: array(ids.sorted().map(String.init)))
    }

    private static func array(_ values: [String]) -> String {
        "[\(values.joined(separator: ","))]"
    }

    private static func stub(from row: SeriesDTO) -> SeriesStub {
        SeriesStub(
            slug: String(row.id),
            title: row.title,
            cover: cover(row.cover),
            adult: !adult.isDisjoint(with: row.tags)
        )
    }
}
