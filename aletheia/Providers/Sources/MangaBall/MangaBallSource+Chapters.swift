//
//  MangaBallSource+Chapters.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Foundation
import SwiftSoup

extension MangaBallSource {
    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        let request = post(
            "chapter/chapter-listing-by-title-id/",
            [("title_id", seriesSlug), ("userSettingsEnabled", "false")],
            adult: true
        )
        let (data, _) = try await requester.send(request, for: self)
        let listing = try JSONDecoder().decode(ChapterListing.self, from: data)

        let numbers = listing.chapters.compactMap(\.number).filter { $0.isFinite && $0 >= 0 }
        let ceiling = Self.ceiling(for: numbers)

        return listing.chapters.flatMap { chapter -> [ChapterEntry] in
            guard let number = chapter.number, number.isFinite, number >= 0, number <= ceiling
            else { return [] }

            return chapter.translations.compactMap { translation -> ChapterEntry? in
                guard let language = Self.language(translation.language) else { return nil }

                return ChapterEntry(
                    slug: translation.id,
                    title: translation.name ?? "",
                    number: number,
                    language: language,
                    scanlator: Self.scanlator(translation.group),
                    url: chapterURL(translation.id),
                    publishedDate: Self.date(from: translation.date)
                )
            }
        }
    }

    static func ceiling(for numbers: [Double]) -> Double {
        guard !numbers.isEmpty else { return .greatestFiniteMagnitude }
        let sorted = numbers.sorted()
        let median = sorted[sorted.count / 2]
        return Swift.max(1000, median * 20)
    }

    static func language(_ code: String?) -> LanguageCode? {
        switch (code ?? "").lowercased() {
        case "en": .english
        case "zh": .chinese
        case "ja", "jp": .japanese
        case "ko", "kr": .korean
        default: nil
        }
    }

    private static func scanlator(_ group: Translation.Group?) -> String {
        if let id = group?.id, !id.isEmpty, id.firstMatch(of: /^[0-9a-f]{24}$/) == nil {
            return id.lowercased()
        }
        if let name = group?.name, !name.isEmpty { return name }
        return "MangaBall"
    }

    private static let published: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    private static func date(from value: String?) -> Date {
        guard let value else { return .distantPast }
        return published.date(from: value) ?? .distantPast
    }
}
