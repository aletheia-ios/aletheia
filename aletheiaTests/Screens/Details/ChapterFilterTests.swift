//
//  ChapterFilterTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("ChapterFilter")
struct ChapterFilterTests {

    private func row(
        progress: Double = 0,
        scanlator: String = "Group",
        language: LanguageCode = .english,
        source: String? = "moe.test.source",
        downloaded: Bool = false
    ) -> ChapterFilter.Row {
        ChapterFilter.Row(
            id: 1, number: 1, title: "", scanlator: scanlator, language: language,
            publishedDate: .distantPast, progress: progress, url: URL(string: "https://example.test")!,
            sourceSlug: source, sourceName: source, sourceIcon: nil, canRead: source != nil,
            downloaded: downloaded)
    }

    @Test
    func empty() {
        let filter = ChapterFilter()

        let plain = filter.matches(row())
        let detached = filter.matches(row(progress: 1, source: nil, downloaded: true))

        #expect(plain)
        #expect(detached)
    }

    @Test(arguments: [
            (ChapterReadState.unread, 0.0, true), (.unread, 0.5, false),
            (.inProgress, 0.5, true), (.inProgress, 0.0, false), (.inProgress, 1.0, false),
            (.finished, 1.0, true), (.finished, 0.99, false),
        ])
    func readState(state: ChapterReadState, progress: Double, expected: Bool) {
        let filter = ChapterFilter(readStates: [state])

        let matched = filter.matches(row(progress: progress))

        #expect(matched == expected)
    }

    @Test
    func anyOf() {
        let filter = ChapterFilter(readStates: [.unread, .finished])

        let unread = filter.matches(row(progress: 0))
        let finished = filter.matches(row(progress: 1))
        let inProgress = filter.matches(row(progress: 0.5))

        #expect(unread)
        #expect(finished)
        #expect(!inProgress)
    }

    @Test
    func allOf() {
        let filter = ChapterFilter(downloads: [.downloaded], languages: [.japanese])

        let both = filter.matches(row(language: .japanese, downloaded: true))
        let wrongLanguage = filter.matches(row(language: .english, downloaded: true))
        let notDownloaded = filter.matches(row(language: .japanese, downloaded: false))

        #expect(both)
        #expect(!wrongLanguage)
        #expect(!notDownloaded)
    }

    @Test
    func detachedSource() {
        let filter = ChapterFilter(sources: [ChapterFilter.detachedSource])

        let removed = filter.matches(row(source: nil))
        let installed = filter.matches(row(source: "moe.test.source"))

        #expect(removed)
        #expect(!installed)
    }

    @Test
    func scanlator() {
        let filter = ChapterFilter(scanlators: ["A"])

        let a = filter.matches(row(scanlator: "A"))
        let b = filter.matches(row(scanlator: "B"))

        #expect(a)
        #expect(!b)
    }

    @Test
    func countAndClear() {
        var filter = ChapterFilter(
            readStates: [.unread], downloads: [.downloaded], sources: ["x"], scanlators: ["y"],
            languages: [.korean])

        let count = filter.count

        #expect(count == 5)

        filter.clear()

        #expect(filter == ChapterFilter())
        #expect(!filter.isActive)
    }
}
