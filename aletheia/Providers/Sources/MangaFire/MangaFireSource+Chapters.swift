//
//  MangaFireSource+Chapters.swift
//  aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import Foundation

extension MangaFireSource {
    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        let first: ChaptersResponse = try await fetch(
            "/api/titles/\(seriesSlug)/chapters", Self.chapterItems(page: 1))

        var items = first.items
        let lastPage = max(1, first.meta?.lastPage ?? 1)

        if lastPage > 1 {
            items += try await withThrowingTaskGroup(of: [ChaptersResponse.Item].self) { group in
                for page in 2...lastPage {
                    group.addTask {
                        let response: ChaptersResponse = try await fetch(
                            "/api/titles/\(seriesSlug)/chapters",
                            Self.chapterItems(page: page)
                        )
                        return response.items
                    }
                }

                var collected: [ChaptersResponse.Item] = []
                for try await page in group { collected += page }
                return collected
            }
        }

        let base = descriptor.baseURL
            .appendingPathComponent("title")
            .appendingPathComponent(seriesSlug)
            .appendingPathComponent("chapter")

        var seen = Set<Int>()
        var entries: [ChapterEntry] = []

        for item in items where seen.insert(item.id).inserted {
            guard let language = LanguageCode(rawValue: item.language) else { continue }

            entries.append(
                ChapterEntry(
                    slug: String(item.id),
                    title: item.name?.isEmpty == false
                        ? item.name! : "Chapter \(Self.number(item.number))",
                    number: item.number,
                    language: language,
                    scanlator: Self.scanlator(for: item.type),
                    url: base.appendingPathComponent(String(item.id)),
                    publishedDate: item.createdAt.map { Date(timeIntervalSince1970: $0) }
                        ?? .distantPast
                ))
        }

        return entries
    }

    private static func chapterItems(page: Int) -> [URLQueryItem] {
        [
            URLQueryItem(name: "sort", value: "number"),
            URLQueryItem(name: "order", value: "desc"),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "limit", value: String(chapterPageSize)),
        ]
    }

    private static func scanlator(for type: String?) -> String {
        switch (type ?? "").lowercased() {
        case "official": "Official"
        case "unofficial": "Unofficial"
        default: "MangaFire"
        }
    }

    private struct ChaptersResponse: Decodable, Sendable {
        let items: [Item]
        let meta: Meta?

        struct Item: Decodable, Sendable {
            let id: Int
            let number: Double
            let name: String?
            let language: String
            let type: String?
            let createdAt: Double?
        }
        struct Meta: Decodable, Sendable {
            let lastPage: Int?
        }
    }

    private static func number(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(value)
    }
}
