//
//  WeebCentralSource+Details.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import SwiftSoup

extension WeebCentralSource {
    func details(seriesSlug: String) async throws -> SeriesDetail {
        let url = descriptor.baseURL
            .appendingPathComponent("series")
            .appendingPathComponent(seriesSlug)

        let data = try await network.get(
            url: url, headers: ["Referer": descriptor.referer.absoluteString])
        let document = try SwiftSoup.parse(String(decoding: data, as: UTF8.self))

        let heading = try document.select("h1").first()?.text() ?? ""
        let raw = try document.select("meta[property=og:title]").first()?.attr("content") ?? heading
        let title = Self.strippingSiteSuffix(raw)

        let synopsis = try document.select("p.whitespace-pre-wrap").first()?.text() ?? ""

        return SeriesDetail(
            slug: seriesSlug,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            altTitles: try Self.associated(in: document),
            synopsis: synopsis.trimmingCharacters(in: .whitespacesAndNewlines),
            url: url,
            classification: Self.classification(try Self.values(in: document, for: "adult").first),
            publication: Self.publication(
                try Self.values(in: document, for: "included_status").first),
            covers: [Self.cover(for: seriesSlug)].compactMap { $0 },
            tags: try Self.values(in: document, for: "included_tag"),
            authors: try Self.values(in: document, for: "author")
        )
    }

    private static func values(in document: Document, for key: String) throws -> [String] {
        try document.select("a[href*=\(key)=]").compactMap { link in
            let href = try link.attr("href")
            guard
                let components = URLComponents(string: href),
                let value = components.queryItems?.first(where: { $0.name == key })?.value,
                !value.isEmpty
            else { return nil }
            return value.replacingOccurrences(of: "+", with: " ")
        }
    }

    private static func associated(in document: Document) throws -> [String] {
        guard let label = try document.select("strong:contains(Associated Name)").first(),
            let list = try label.parent()?.select("ul").first()
        else { return [] }

        return try list.select("li").map {
            try $0.text().trimmingCharacters(in: .whitespacesAndNewlines)
        }
        .filter { !$0.isEmpty }
    }

    private static func classification(_ adult: String?) -> Classification {
        switch adult {
        case "False": .Safe
        case "True": .Explicit
        default: .Unknown
        }
    }

    private static func publication(_ status: String?) -> Publication {
        switch status {
        case "Ongoing": .Ongoing
        case "Complete": .Completed
        case "Hiatus": .Hiatus
        case "Canceled": .Cancelled
        default: .Unknown
        }
    }
}
