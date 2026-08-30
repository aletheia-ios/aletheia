//
//  NHentaiSource+Search.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension NHentaiSource {
    func search(_ query: SearchQuery) async throws -> SearchPage<SeriesStub> {
        let raw = (query.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if query.page == 1, query.filters.isEmpty,
            (1...7).contains(raw.count), raw.allSatisfy({ $0.isASCII && $0.isNumber }),
            let match = await gallery(code: raw)
        {
            return SearchPage(items: [match], next: nil)
        }

        var terms: [String] = raw.isEmpty ? [] : [raw]
        for case .multiSelect(let scope, let included, let excluded) in query.filters {
            terms.append(contentsOf: included.map { "\(scope):\"\(Self.quotable($0))\"" })
            terms.append(contentsOf: excluded.map { "-\(scope):\"\(Self.quotable($0))\"" })
        }

        let text = terms.isEmpty ? "*" : terms.joined(separator: " ")

        let response: SearchResponse = try await get(
            Self.url(
                "search",
                [
                    .init(name: "query", value: text),
                    .init(name: "sort", value: resolvedSort(for: query).optionID),
                    .init(name: "page", value: String(query.page)),
                ]))
        return SearchPage(
            items: response.result.map(Self.stub),
            next: query.page < response.numPages ? query.page + 1 : nil
        )
    }

    private static func quotable(_ name: String) -> String {
        name.replacingOccurrences(of: "\"", with: "")
    }

    private static func stub(from item: SearchItem) -> SeriesStub {
        let composite = item.englishTitle ?? item.japaneseTitle
        let names = composite.map {
            titles(stripped($0), language: language(from: item.tagIDs ?? []))
        }

        return SeriesStub(
            slug: String(item.id),
            title: names?.first ?? "Untitled",
            cover: thumbs.appendingPathComponent(item.thumbnail),
            adult: true
        )
    }

    func gallery(code: String) async -> SeriesStub? {
        let url = Self.url("galleries/\(code)", [.init(name: "include", value: "images,tags")])
        if let gallery: Gallery = try? await get(url) {
            let names =
                gallery.title.pretty.map {
                    Self.titles($0, language: Self.language(from: gallery.tags))
                } ?? []
            return SeriesStub(
                slug: String(gallery.id),
                title: names.first ?? gallery.title.english ?? gallery.title.japanese ?? "Untitled",
                cover: gallery.cover.map { Self.thumbs.appendingPathComponent($0.path) },
                adult: true
            )
        }

        guard let detail = try? await archived(code) else { return nil }
        return SeriesStub(
            slug: detail.slug, title: detail.title, cover: detail.covers.first, adult: true)
    }
}
