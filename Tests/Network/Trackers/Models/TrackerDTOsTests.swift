//
//  TrackerDTOsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("TrackerCandidate")
struct TrackerCandidateTests {

    @Test(
        arguments: [
            ("Novel", true), ("Light novel", true), ("Light_novel", true), ("NOVEL", true),
            ("One-shot", false), (nil, false),
        ] as [(String?, Bool)])
    func isNovel(format: String?, expected: Bool) {
        #expect(TrackerCandidate(id: 1, title: "T", format: format).isNovel == expected)
    }
}

@Suite("TrackerEntry")
struct TrackerEntryTests {

    @Test
    func unlisted() {
        #expect(TrackerEntry(remoteId: 1, title: "T", progress: 5).isListed == false)
    }

    @Test
    func listedById() {
        #expect(TrackerEntry(remoteId: 1, title: "T", entryId: 9).isListed)
    }

    @Test
    func listedByStatus() {
        #expect(TrackerEntry(remoteId: 1, title: "T", status: .planning).isListed)
    }

    @Test
    func candidate() {
        let entry = TrackerEntry(
            remoteId: 7, title: "T", totalChapters: 20,
            cover: URL(string: "https://cdn.test/c.jpg"),
            year: 2019, authors: "A", synopsis: "S", format: "Novel", publication: .Hiatus,
            adult: true, entryId: 3, status: .reading, progress: 4)

        let candidate = entry.candidate

        #expect(
            candidate
                == TrackerCandidate(
                    id: 7, title: "T", cover: URL(string: "https://cdn.test/c.jpg"), year: 2019,
                    totalChapters: 20, status: .Hiatus, adult: true, authors: "A", synopsis: "S",
                    format: "Novel"))
    }
}
