//
//  HentaiNexusSource+Details.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation
import SwiftSoup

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

    static func fields(in document: Document) throws -> [String: String] {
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
