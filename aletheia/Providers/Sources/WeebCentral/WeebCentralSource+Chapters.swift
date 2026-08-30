//
//  WeebCentralSource+Chapters.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import SwiftSoup

extension WeebCentralSource {
    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        let url = descriptor.baseURL
            .appendingPathComponent("series")
            .appendingPathComponent(seriesSlug)
            .appendingPathComponent("full-chapter-list")

        let data = try await network.get(
            url: url, headers: ["Referer": descriptor.referer.absoluteString])
        let document = try SwiftSoup.parse(String(decoding: data, as: UTF8.self))

        let rows = try document.select("a[href*=/chapters/]")

        return try rows.compactMap { row -> ChapterEntry? in
            let href = try row.attr("href")
            guard let slug = href.split(separator: "/").last.map(String.init), !slug.isEmpty else {
                return nil
            }

            let label =
                try row.select("span")
                .map { $0.ownText() }
                .first { !$0.isEmpty } ?? ""
            let published = try row.select("time[datetime]").first()?.attr("datetime")

            return ChapterEntry(
                slug: slug,
                title: label.trimmingCharacters(in: .whitespacesAndNewlines),
                number: Self.number(from: label),
                language: .english,
                scanlator: descriptor.name,
                url: descriptor.baseURL.appendingPathComponent("chapters").appendingPathComponent(
                    slug),
                publishedDate: Self.date(from: published)
            )
        }
    }

    private static func number(from label: String) -> Double {
        let digits = label.reversed().prefix { $0.isNumber || $0 == "." }
        return Double(String(digits.reversed())) ?? 0
    }

    private static func date(from value: String?) -> Date {
        guard let value else { return .distantPast }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let parsed = formatter.date(from: value) { return parsed }

        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value) ?? .distantPast
    }
}
