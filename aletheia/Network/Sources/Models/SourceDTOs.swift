//
//  SourceDTOs.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

struct SeriesStub: Sendable, Hashable {
    let slug: String
    let title: String
    let cover: URL?
    let latestChapterNumber: Double?
    let latestChapterDate: Date?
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
}
