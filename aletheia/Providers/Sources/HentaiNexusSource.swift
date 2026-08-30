//
//  HentaiNexusSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation
import SwiftSoup

struct HentaiNexusSource: SourceService {
    let network: NetworkConfiguration

    private enum Selector {
        static let card = "div.column"
        static let cardLink = "a[href^=/view/]"
        static let cardTitle = "p.card-header-title"
        static let cardCover = "div.card-image img"
        static let next = "a.pagination-next[href]"
        static let details = "table.view-page-details"
        static let detailRow = "td.viewcolumn"
        static let title = "h1.title"
        static let cover = "figure.image img"
        static let tag = "span.tag a"
        static let reader = "script:containsData(initReader)"
    }

    private enum Route {
        static let popular = "popular"
        static let hot = "hot"
    }

    let descriptor = SourceDescriptor(
        slug: "hentainexus",
        name: "HentaiNexus",
        description: "English-translated doujinshi and hentai, in high-quality scans. Adult only.",
        icon: .hentaiNexus,
        languages: [.english],
        baseURL: URL(string: "https://hentainexus.com")!,
        referer: URL(string: "https://hentainexus.com")!,
        supportedFilters: Self.filters,
        supportedSort: .init(
            options: [.init(id: "recent", name: "Recently Added")],
            defaultSort: "recent"
        ),
        adultOnly: true,
        quotableSlug: true
    )

    var presets: [SourcePreset] {
        [
            .init(
                id: "popular", name: "Popular", subtitle: "Most favourited",
                order: 0, route: Route.popular),
            .init(
                id: "hot", name: "Hot Now", subtitle: "Trending this moment",
                order: 1, route: Route.hot),
        ]
    }

    var pingURL: URL { descriptor.baseURL.appendingPathComponent("explore/categories/tag") }
}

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

extension HentaiNexusSource {
    func details(seriesSlug: String) async throws -> SeriesDetail {
        let url = descriptor.baseURL.appendingPathComponent("view/\(seriesSlug)")
        let document = try SwiftSoup.parse(try await html(at: url))
        let fields = try Self.fields(in: document)

        let tags = try document.select(Selector.tag).compactMap { element -> String? in
            let text = try element.text()
            let name = text.replacing(Self.tagCount, with: "").trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? nil : name
        }

        let cover = try document.select(Selector.cover).first()
            .flatMap { try URL(string: $0.attr("src")) }

        let authors = [fields["Artist"], fields["Author"], fields["Circle"]]
            .compactMap { $0 }
            .filter { !$0.isEmpty }

        return SeriesDetail(
            slug: seriesSlug,
            title: try document.select(Selector.title).first()?.text() ?? "",
            altTitles: [],
            synopsis: fields["Description"] ?? "",
            url: url,
            classification: .Explicit,
            publication: .Completed,
            covers: [cover].compactMap { $0 },
            tags: tags,
            authors: authors
        )
    }

    private static func fields(in document: Document) throws -> [String: String] {
        guard let table = try document.select(Selector.details).first() else { return [:] }

        var fields: [String: String] = [:]
        for row in try table.select("tr") {
            let cells = try row.select("td")
            guard cells.size() >= 2, let label = try cells.first()?.text(),
                let value = try cells.last()?.text()
            else { continue }
            fields[label.trimmingCharacters(in: .whitespaces)] =
                value.replacing(tagCount, with: "").trimmingCharacters(in: .whitespaces)
        }
        return fields
    }

    private static let tagCount = /\s*\([\d,]+\)/
}

extension HentaiNexusSource {
    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        let url = descriptor.baseURL.appendingPathComponent("view/\(seriesSlug)")
        let document = try SwiftSoup.parse(try await html(at: url))
        let fields = try Self.fields(in: document)

        return [
            ChapterEntry(
                slug: seriesSlug,
                title: "",
                number: 1,
                language: .english,
                scanlator: descriptor.name,
                url: descriptor.baseURL.appendingPathComponent("read/\(seriesSlug)"),
                publishedDate: Self.published(fields["Published"]) ?? .distantPast
            )
        ]
    }

    private static func published(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        return formatter.date(from: value)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "d MMMM yyyy"
        return formatter
    }()
}

extension HentaiNexusSource {
    func content(seriesSlug: String, chapterSlug: String) async throws -> [PageURL] {
        let url = descriptor.baseURL.appendingPathComponent("read/\(chapterSlug)")
        let document = try SwiftSoup.parse(try await html(at: url))

        guard let script = try document.select(Selector.reader).first()?.data(),
            let blob = Self.blob(in: script)
        else { throw URLError(.cannotParseResponse) }

        let payload = try JSONDecoder().decode(
            [Page].self, from: try HentaiNexusDecoder.decode(blob))

        return payload
            .filter { $0.type == "image" }
            .enumerated()
            .compactMap { index, page in
                (page.fallback ?? page.avif).flatMap(URL.init(string:))
                    .map { PageURL(index: index, url: $0) }
            }
    }

    private static func blob(in script: String) -> String? {
        guard let opening = script.range(of: "initReader(\"") else { return nil }
        let rest = script[opening.upperBound...]
        guard let closing = rest.range(of: "\"") else { return nil }
        return String(rest[..<closing.lowerBound])
    }

    private struct Page: Decodable {
        let type: String
        let avif: String?
        let fallback: String?

        enum CodingKeys: String, CodingKey {
            case type
            case avif = "image_avif"
            case fallback = "image_fallback"
        }
    }
}

extension HentaiNexusSource {
    private func html(at url: URL) async throws -> String {
        let data = try await network.get(
            url: url, headers: ["Referer": descriptor.referer.absoluteString])
        return String(decoding: data, as: UTF8.self)
    }

    static let filters: [SourceFilter] = {
        let vocabulary = load("hentainexus-tags")
        let namespaces: [(scope: String, name: String)] = [
            ("tag", "Tags"),
            ("artist", "Artists"),
            ("circle", "Circles"),
            ("parody", "Parodies"),
            ("magazine", "Magazines"),
            ("publisher", "Publishers"),
            ("event", "Events"),
        ]

        return namespaces.map { scope, name in
            let options = (vocabulary[scope] ?? []).map {
                SourceFilter.Option(id: $0.name, name: $0.name.localizedCapitalized)
            }
            return .multiSelect(id: scope, name: name, options: options, canExclude: true)
        }
    }()

    private static func load(_ resource: String) -> [String: [Entry]] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let entries = try? JSONDecoder().decode([String: [Entry]].self, from: data)
        else {
            AppLog.shared.log(
                "vocabulary \(resource).json missing or unreadable", level: .warning,
                category: "source")
            return [:]
        }
        return entries
    }

    private struct Entry: Decodable {
        let name: String

        enum CodingKeys: String, CodingKey {
            case name = "n"
        }
    }
}
