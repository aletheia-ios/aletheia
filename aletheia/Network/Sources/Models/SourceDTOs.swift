//
//  SourceDTOs.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation
import CoreGraphics

struct SeriesStub: Sendable, Hashable {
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

struct SeriesDetail: Sendable {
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

struct ChapterEntry: Sendable {
    let slug: String
    let title: String
    let number: Double
    let language: LanguageCode
    let scanlator: String
    let url: URL
    let publishedDate: Date
}

struct PageURL: Sendable {
    let index: Int
    let url: URL
    let size: PageSize?

    init(index: Int, url: URL, size: PageSize? = nil) {
        self.index = index
        self.url = url
        self.size = size
    }
}

struct PageSize: Sendable, Equatable {
    let width: Int
    let height: Int
    let exactness: Exactness

    enum Exactness: Sendable {
        case exact
        case ratio
    }

    var aspectRatio: CGFloat? {
        guard width > 0, height > 0 else { return nil }
        return CGFloat(height) / CGFloat(width)
    }
}
