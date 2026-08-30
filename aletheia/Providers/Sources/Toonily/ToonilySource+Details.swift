//
//  ToonilySource+Details.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import SwiftSoup

extension ToonilySource {
    func details(seriesSlug: String) async throws -> SeriesDetail {
        let url = seriesURL(seriesSlug)
        let (data, response) = try await requester.send(request(url, mature: true), for: self)
        let document = try SwiftSoup.parse(String(decoding: data, as: UTF8.self))

        let title = try document.select(Selector.title).first()?.text() ?? ""
        let synopsis = try document.select(Selector.synopsis).first()?.text() ?? ""
        let authors = try
            (document.select(Selector.author).map { try $0.text() }
            + document.select(Selector.artist).map { try $0.text() })
            .filter { !$0.isEmpty }

        let cover = try document.select(Selector.cover).first().flatMap {
            try Self.imageURL(from: $0)
        }
        let tags = try document.select(Selector.genres).map { try $0.text() }.filter { !$0.isEmpty }

        let canonical = response.url.flatMap { Self.slug(from: $0.path) } ?? seriesSlug

        return SeriesDetail(
            slug: canonical,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            altTitles: [],
            synopsis: synopsis.trimmingCharacters(in: .whitespacesAndNewlines),
            url: url,
            classification: Self.classification(tags: tags),
            publication: try Self.publication(of: document),
            covers: [cover.map(Self.fullResolution)].compactMap { $0 },
            tags: tags,
            authors: authors
        )
    }

    private static func classification(tags: [String]) -> Classification {
        let adult = tags.contains { tag in
            let lowered = tag.lowercased()
            return lowered.contains("mature") || lowered.contains("adult")
        }
        return adult ? .Explicit : .Safe
    }

    private static func publication(of document: Document) throws -> Publication {
        let texts = try document.select(Selector.status).map { try $0.text().lowercased() }
        for text in texts {
            if text.contains("ongoing") { return .Ongoing }
            if text.contains("complet") || text.contains("end") { return .Completed }
            if text.contains("hiatus") || text.contains("hold") { return .Hiatus }
            if text.contains("cancel") { return .Cancelled }
        }
        return .Unknown
    }
}
