//
//  RecentSearchesTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("RecentSearches")
struct RecentSearchesTests {
    private func store() -> RecentSearches {
        RecentSearches(key: "test.recent.\(UUID().uuidString)")
    }

    @Test
    func dropsPrefixes() {
        let recents = store()
        defer { recents.clear() }

        recents.record("sol")
        recents.record("solo leveling")

        #expect(recents.entries == ["solo leveling"])
    }

    @Test
    func keepsEight() {
        let recents = store()
        defer { recents.clear() }

        for index in 0..<10 {
            recents.record("query \(index)x")
        }

        #expect(recents.entries.count == 8)
        #expect(recents.entries.first == "query 9x")
    }

    @Test
    func storesAreSeparate() {
        let titles = store()
        let stories = store()
        defer {
            titles.clear()
            stories.clear()
        }

        titles.record("tower of god")

        #expect(titles.entries == ["tower of god"])
        #expect(stories.entries.isEmpty)
    }
}
