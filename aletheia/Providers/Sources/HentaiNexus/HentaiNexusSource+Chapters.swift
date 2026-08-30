//
//  HentaiNexusSource+Chapters.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation
import SwiftSoup

extension HentaiNexusSource {
    func chapters(seriesSlug: String) async throws -> [ChapterEntry] {
        let url = descriptor.baseURL.appendingPathComponent("view/\(seriesSlug)")
        let document = try SwiftSoup.parse(try await html(at: url))
        let fields = try Self.fields(in: document)

        return [
            ChapterEntry(
                slug: seriesSlug,
                title: "",
                number: 1,
                language: .english,
                scanlator: descriptor.name,
                url: descriptor.baseURL.appendingPathComponent("read/\(seriesSlug)"),
                publishedDate: Self.published(fields["Published"]) ?? .distantPast
            )
        ]
    }

    private static func published(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        return formatter.date(from: value)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "d MMMM yyyy"
        return formatter
    }()
}
