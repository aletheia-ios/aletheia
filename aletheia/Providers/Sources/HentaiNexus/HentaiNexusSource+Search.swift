//
//  HentaiNexusSource+Search.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation
import SwiftSoup

extension HentaiNexusSource {
    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        if query.route == Route.hot {
            let html = try await html(at: descriptor.baseURL.appendingPathComponent("explore/hot"))
            return SearchPage(items: try Self.stubs(from: html), next: nil)
        }

        let raw = (query.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if query.route == nil, query.page == 1, query.filters.isEmpty,
            (1...7).contains(raw.count), raw.allSatisfy({ $0.isASCII && $0.isNumber }),
            let match = await gallery(id: raw)
        {
            return SearchPage(items: [match], next: nil)
        }

        let terms =
            query.route == Route.popular
            ? "sort:popular"
            : Self.terms(for: query)

        let html = try await html(at: try url(page: query.page, terms: terms))
        let document = try SwiftSoup.parse(html)
        let more = try !document.select(Selector.next).isEmpty()

        return SearchPage(
            items: try Self.stubs(from: document),
            next: more ? query.page + 1 : nil
        )
    }

    private func url(page: Int, terms: String) throws -> URL {
        var base = descriptor.baseURL
        if page > 1 {
            base = base.appendingPathComponent("page/\(page)")
        }

        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            throw URLError(.badURL)
        }
        if !terms.isEmpty {
            components.queryItems = [.init(name: "q", value: terms)]
        }
        guard let url = components.url else { throw URLError(.badURL) }
        return url
    }

    private static func terms(for query: SearchQuery) -> String {
        var parts: [String] = []

        for selection in query.filters {
            guard case .multiSelect(let id, let included, let excluded) = selection else { continue }
            parts += included.map { "\(id):\(quoted($0))" }
            parts += excluded.map { "-\(id):\(quoted($0))" }
        }

        if let text = query.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            parts.append(text)
        }

        return parts.joined(separator: " ")
    }

    private static func quoted(_ value: String) -> String {
        value.contains(" ") ? "\"\(value)\"" : value
    }

    private static func stubs(from html: String) throws -> [SeriesStub] {
        try stubs(from: try SwiftSoup.parse(html))
    }

    private static func stubs(from document: Document) throws -> [SeriesStub] {
        try document.select(Selector.card).compactMap { card -> SeriesStub? in
            guard let link = try card.select(Selector.cardLink).first(),
                let slug = identifier(from: try link.attr("href")),
                let title = try card.select(Selector.cardTitle).first()?.text(),
                !title.isEmpty
            else { return nil }

            let cover = try card.select(Selector.cardCover).first()
                .flatMap { try URL(string: $0.attr("src")) }

            return SeriesStub(slug: slug, title: title, cover: cover, adult: true)
        }
    }

    private func gallery(id: String) async -> SeriesStub? {
        let url = descriptor.baseURL.appendingPathComponent("view/\(id)")

        guard let html = try? await html(at: url),
            let document = try? SwiftSoup.parse(html),
            let heading = try? document.select(Selector.title).first(),
            let title = try? heading.text(),
            !title.isEmpty
        else { return nil }

        let cover = try? document.select(Selector.cover).first()
            .flatMap { try URL(string: $0.attr("src")) }

        return SeriesStub(slug: id, title: title, cover: cover ?? nil, adult: true)
    }

    private static func identifier(from href: String) -> String? {
        href.split(separator: "/").last.map(String.init).flatMap { Int($0) != nil ? $0 : nil }
    }
}
