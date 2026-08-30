//
//  MangaBallSource+Details.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Foundation
import SwiftSoup

extension MangaBallSource {
    func details(seriesSlug: String) async throws -> SeriesDetail {
        let url = seriesURL(seriesSlug)
        let (data, response) = try await requester.send(get(url), for: self)
        let document = try SwiftSoup.parse(String(decoding: data, as: UTF8.self))

        let title = try document.select(Selector.title).first()?.text() ?? ""
        let synopsis = try document.select(Selector.synopsis).first()?.text() ?? ""
        let cover = try document.select(Selector.cover).first()?.attr("src")
        let tags = try Self.unique(document.select(Selector.tags).map { try $0.text() })
        let authors = try Self.unique(document.select(Selector.authors).map { try $0.text() })

        return SeriesDetail(
            slug: seriesSlug,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            altTitles: try Self.altTitles(of: document),
            synopsis: synopsis.trimmingCharacters(in: .whitespacesAndNewlines),
            url: response.url ?? url,
            classification: Self.classification(tags: tags),
            publication: try Self.publication(of: document),
            covers: [cover.flatMap { URL(string: $0) }].compactMap { $0 },
            tags: tags,
            authors: authors
        )
    }

    private static func altTitles(of document: Document) throws -> [String] {
        guard let container = try document.select(Selector.altTitles).first() else { return [] }
        let titles = container.getChildNodes()
            .compactMap {
                ($0 as? TextNode)?.text().trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
        return unique(titles)
    }

    private static func classification(tags: [String]) -> Classification {
        let sensitivities = tags.compactMap { Tag.sensitivities[$0.lowercased()] }
        if sensitivities.contains(.adult) { return .Explicit }
        if sensitivities.contains(.suggestive) { return .Suggestive }
        return .Unknown
    }

    private static func publication(of document: Document) throws -> Publication {
        for badge in try document.select(Selector.status) {
            let classes = try badge.className()
            guard let match = classes.firstMatch(of: /status-([a-z]+)-title/) else { continue }
            return Publication(status: String(match.1))
        }
        return .Unknown
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen: Set<String> = []
        return
            values
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
