//
//  MangaFireSource+Details.swift
//  aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import Foundation

extension MangaFireSource {
    func details(seriesSlug: String) async throws -> SeriesDetail {
        let response: TitleResponse = try await fetch("/api/titles/\(seriesSlug)")
        let data = response.data

        let tags =
            (data.genres ?? []).map(\.title)
            + (data.themes ?? []).map(\.title)
            + (data.demographics ?? []).map(\.title)
        let authors = (data.authors ?? []).map(\.title) + (data.artists ?? []).map(\.title)

        let cover = data.poster?.large ?? data.poster?.medium ?? data.poster?.small
        let covers = cover.flatMap { URL(string: $0) }.map { [$0] } ?? []

        let url = data.url.flatMap { URL(string: $0, relativeTo: descriptor.baseURL)?.absoluteURL }

        return SeriesDetail(
            slug: data.hid,
            title: data.title,
            altTitles: data.altTitles ?? [],
            synopsis: HTMLMarkdown.from(data.synopsisHtml ?? ""),
            url: url
                ?? descriptor.baseURL.appendingPathComponent("title").appendingPathComponent(
                    seriesSlug),
            classification: Classification(rating: data.contentRating),
            publication: Publication(status: data.status),
            covers: covers,
            tags: tags,
            authors: authors
        )
    }

    private struct TitleResponse: Decodable, Sendable {
        let data: Detail

        struct Detail: Decodable, Sendable {
            let hid: String
            let title: String
            let url: String?
            let status: String?
            let contentRating: String?
            let poster: Poster?
            let synopsisHtml: String?
            let altTitles: [String]?
            let genres: [Tag]?
            let themes: [Tag]?
            let demographics: [Tag]?
            let authors: [Tag]?
            let artists: [Tag]?
        }
        struct Tag: Decodable, Sendable {
            let title: String
        }
    }
}
