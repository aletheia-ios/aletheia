//
//  ReaderPages.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import CoreGraphics
import Foundation

struct ReaderPage: Identifiable, Hashable, Sendable {
    let chapter: ReaderChapter.ID
    let index: Int
    let url: URL
    let headers: [String: String]
    let size: CGSize?

    var id: Self { self }

    init(
        chapter: ReaderChapter.ID,
        index: Int,
        url: URL,
        headers: [String: String] = [:],
        size: CGSize? = nil
    ) {
        self.chapter = chapter
        self.index = index
        self.url = url
        self.headers = headers
        self.size = size
    }
}

extension ReaderPage {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.chapter == rhs.chapter && lhs.index == rhs.index && lhs.url == rhs.url
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(chapter)
        hasher.combine(index)
        hasher.combine(url)
    }
}

enum ReaderItem: Hashable, Sendable {
    case page(ReaderPage)
    case separator(ReaderBoundary)

    var page: ReaderPage? {
        guard case let .page(page) = self else { return nil }
        return page
    }
}

enum ReaderBoundary: Hashable, Sendable {
    case start
    case after(ReaderChapter.ID)
}

enum ReadingDirection: Sendable {
    case forward
    case backward
}

protocol ReaderPageSource: Sendable {
    func pages(for chapter: ReaderChapter.ID) async throws -> [ReaderPage]
}
