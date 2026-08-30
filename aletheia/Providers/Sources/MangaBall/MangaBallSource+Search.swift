//
//  MangaBallSource+Search.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Foundation
import SwiftSoup

extension MangaBallSource {
    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        let gateOpen = allowsAdult(for: query)
        let text = query.text ?? ""

        var (data, response) = try await requester.send(
            post("title/search-advanced/", Self.fields(for: query, text: text), adult: gateOpen),
            for: self
        )

        if Self.isBlocked(status: response.statusCode, body: data) {
            let cleaned = Self.sanitized(text)
            guard cleaned != text else {
                AppLog.shared.log(
                    "[mangaball] waf blocked \"\(text)\" and the denylist matched nothing - a new trigger word is live",
                    level: .warning,
                    category: "source"
                )
                throw NetworkError.badResponse(status: response.statusCode, response: response)
            }
            (data, response) = try await requester.send(
                post(
                    "title/search-advanced/", Self.fields(for: query, text: cleaned),
                    adult: gateOpen),
                for: self
            )
        }

        guard (200...299).contains(response.statusCode) else {
            throw NetworkError.badResponse(status: response.statusCode, response: response)
        }

        let page = try JSONDecoder().decode(SearchResponse.self, from: data)
        let stubs = page.data.map { item in
            SeriesStub(
                slug: item.id,
                title: item.name,
                cover: item.cover.flatMap { URL(string: $0) },
                adult: item.adult ?? false
            )
        }

        let next =
            page.pagination.currentPage < page.pagination.lastPage
            ? page.pagination.currentPage + 1
            : nil
        return SearchPage(items: stubs, next: next)
    }

    private static func fields(for query: SearchQuery, text: String) -> [(String, String)] {
        var fields: [(String, String)] = [
            ("search_input", text),
            ("filters[page]", String(query.page)),
            ("filters[userSettingsEnabled]", "false"),
        ]

        let sort = query.sort ?? SortSelection(optionID: "updated_chapters_desc")
        fields.append(("filters[sort]", sort.optionID))

        var includedMode = "and"
        var excludedMode = "and"

        for filter in query.filters {
            switch filter {
            case .multiSelect(let id, let included, let excluded) where id == "tags":
                fields.append(contentsOf: included.map { ("filters[tag_included_ids][]", $0) })
                fields.append(contentsOf: excluded.map { ("filters[tag_excluded_ids][]", $0) })
            case .select(let id, let optionID) where id == "tag_included_mode":
                includedMode = optionID
            case .select(let id, let optionID) where id == "tag_excluded_mode":
                excludedMode = optionID
            case .select(let id, let optionID)
            where ["demographic", "publicationStatus", "originalLanguages"].contains(id):
                fields.append(("filters[\(id)]", optionID))
            default:
                break
            }
        }

        fields.append(("filters[tag_included_mode]", includedMode))
        fields.append(("filters[tag_excluded_mode]", excludedMode))
        return fields
    }

    private static func isBlocked(status: Int, body: Data) -> Bool {
        status == 403
            && String(decoding: body, as: UTF8.self).contains("Malicious payload detected")
    }

    static func sanitized(_ text: String) -> String {
        let kept = text.split(separator: " ", omittingEmptySubsequences: true).filter { token in
            var word = token.lowercased().trimmingCharacters(in: .punctuationCharacters)
            for possessive in ["'s", "\u{2019}s"] where word.hasSuffix(possessive) {
                word.removeLast(possessive.count)
            }
            return !denied.contains(word)
        }
        return kept.joined(separator: " ")
    }
}
