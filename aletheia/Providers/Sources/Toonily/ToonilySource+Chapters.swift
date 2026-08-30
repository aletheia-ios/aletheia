//
//  ToonilySource+Chapters.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import SwiftSoup

extension ToonilySource {
    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        let url = seriesURL(seriesSlug).appendingPathComponent("ajax/chapters")
        let (data, _) = try await requester.send(
            request(url, method: "POST", body: Data(), mature: true), for: self)
        let document = try SwiftSoup.parse(String(decoding: data, as: UTF8.self))

        return try document.select(Selector.chapterRow).compactMap { row -> ChapterEntry? in
            guard let link = try row.select("a").first() else { return nil }

            let href = try link.attr("href")
            guard let slug = href.split(separator: "/").last.map(String.init), !slug.isEmpty else {
                return nil
            }

            let title = try link.text().trimmingCharacters(in: .whitespacesAndNewlines)
            let date = try row.select(Selector.chapterDate).first()?.text()

            return ChapterEntry(
                slug: slug,
                title: title,
                number: Self.number(from: title),
                language: .english,
                scanlator: descriptor.name,
                url: seriesURL(seriesSlug).appendingPathComponent(slug),
                publishedDate: Self.date(from: date)
            )
        }
    }

    static func number(from label: String) -> Double {
        let digits = label.reversed().prefix { $0.isNumber || $0 == "." }
        return Double(String(digits.reversed())) ?? 0
    }

    private static let absolute: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d, yy"
        return formatter
    }()

    private static let absoluteLong: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMMM d, yyyy"
        return formatter
    }()

    static func date(from value: String?) -> Date {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty
        else {
            return .distantPast
        }

        if value.contains("UP") || value.lowercased().contains("today") {
            return .now
        }
        if value.lowercased().contains("yesterday") {
            return .now.addingTimeInterval(-86_400)
        }
        if let parsed = absolute.date(from: value) ?? absoluteLong.date(from: value) {
            return parsed
        }
        return relative(from: value.lowercased()) ?? .distantPast
    }

    private static func relative(from value: String) -> Date? {
        guard value.contains("ago"),
            let match = value.firstMatch(of: /(\d+)\s*(min|hour|day|week|month|year)/)
        else { return nil }

        guard let count = Double(match.1) else { return nil }
        let unit: TimeInterval =
            switch match.2 {
            case "min": 60
            case "hour": 3_600
            case "day": 86_400
            case "week": 604_800
            case "month": 2_592_000
            default: 31_536_000
            }
        return .now.addingTimeInterval(-count * unit)
    }
}
