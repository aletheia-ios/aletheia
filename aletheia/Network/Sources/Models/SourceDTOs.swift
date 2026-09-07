//
//  SourceDTOs.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import CoreGraphics
import Foundation

struct SeriesStub: Codable, Sendable, Hashable {
    let slug: String
    let title: String
    let cover: URL?

    let adult: Bool

    init(slug: String, title: String, cover: URL?, adult: Bool = false) {
        self.slug = slug
        self.title = title
        self.cover = cover
        self.adult = adult
    }
}

struct SeriesDetail: Codable, Sendable {
    let slug: String
    let title: String
    let altTitles: [String]
    let synopsis: String
    let url: URL
    let classification: Classification
    let publication: Publication
    let covers: [URL]
    let tags: [String]
    let authors: [String]
}

struct ChapterEntry: Codable, Sendable {
    let slug: String
    let title: String
    let number: Double
    let language: LanguageCode
    let scanlator: String
    let url: URL
    let publishedDate: Date

    init(
        slug: String, title: String, number: Double, language: LanguageCode, scanlator: String,
        url: URL, publishedDate: Date
    ) {
        self.slug = slug
        self.title = title
        self.number = number
        self.language = language
        self.scanlator = scanlator
        self.url = url
        self.publishedDate = publishedDate
    }

    private enum CodingKeys: String, CodingKey {
        case slug, title, number, language, scanlator, url, publishedDate
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        slug = try container.decode(String.self, forKey: .slug)
        title = try container.decode(String.self, forKey: .title)
        number = try container.decode(Double.self, forKey: .number)
        language = try container.decode(LanguageCode.self, forKey: .language)
        scanlator = try container.decode(String.self, forKey: .scanlator)
        url = try container.decode(URL.self, forKey: .url)
        publishedDate =
            try container.decodeIfPresent(Double.self, forKey: .publishedDate)
            .map { Date(timeIntervalSince1970: $0 / 1000) } ?? .distantPast
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(slug, forKey: .slug)
        try container.encode(title, forKey: .title)
        try container.encode(number, forKey: .number)
        try container.encode(language, forKey: .language)
        try container.encode(scanlator, forKey: .scanlator)
        try container.encode(url, forKey: .url)
        try container.encode(publishedDate.timeIntervalSince1970 * 1000, forKey: .publishedDate)
    }
}

struct PageURL: Codable, Sendable {
    let index: Int
    let url: URL
    let size: PageSize?

    let meta: [String: String]?

    init(index: Int, url: URL, size: PageSize? = nil, meta: [String: String]? = nil) {
        self.index = index
        self.url = url
        self.size = size
        self.meta = meta
    }
}

struct PageSize: Codable, Sendable, Equatable {
    let width: Int
    let height: Int
    let exactness: Exactness

    enum Exactness: String, Codable, Sendable {
        case exact
        case ratio
    }

    var aspectRatio: CGFloat? {
        guard width > 0, height > 0 else { return nil }
        return CGFloat(height) / CGFloat(width)
    }
}
