//
//  MigrationSearchingTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("LiveMigrationSearcher")
struct LiveMigrationSearcherTests {

    private func source(_ slug: String, titles: [String], failing: Bool = false) -> FakeSource {
        var source = FakeSource(slug: slug)
        source.stubs = titles.map { SeriesStub(slug: "\(slug)-\($0)", title: $0, cover: nil) }
        if failing { source.failure = NetworkError.offline }
        return source
    }

    @Test
    func fanOut() async {
        let sources: [Source] = [
            source("alpha", titles: ["Tower"]), source("beta", titles: ["Tower Side Story"]),
        ]

        let match = await LiveMigrationSearcher().search(title: "Nothing Exact", in: sources)

        #expect(
            Set(match.candidates.map(\.id)) == ["alpha:alpha-Tower", "beta:beta-Tower Side Story"])
        #expect(match.selected == nil)
    }

    @Test
    func autoPick() async {
        let sources: [Source] = [
            source("alpha", titles: ["TOWER OF GOD", "Tower Side Story"]),
            source("beta", titles: ["Tower"]),
        ]

        let match = await LiveMigrationSearcher().search(title: "T\u{F3}wer of God", in: sources)

        #expect(match.selected?.id == "alpha:alpha-TOWER OF GOD")
    }

    @Test
    func ambiguous() async {
        let sources: [Source] = [
            source("alpha", titles: ["Tower"]), source("beta", titles: ["tower"]),
        ]

        let match = await LiveMigrationSearcher().search(title: "Tower", in: sources)

        #expect(match.candidates.count == 2)
        #expect(match.selected == nil)
    }

    @Test
    func partialFailure() async {
        let sources: [Source] = [
            source("alpha", titles: [], failing: true), source("beta", titles: ["Tower"]),
        ]

        let match = await LiveMigrationSearcher().search(title: "Tower", in: sources)

        #expect(match.selected?.id == "beta:beta-Tower")
    }

    @Test
    func allFail() async {
        let sources: [Source] = [
            source("alpha", titles: [], failing: true), source("beta", titles: [], failing: true),
        ]

        let match = await LiveMigrationSearcher().search(title: "Tower", in: sources)

        #expect(match == .failed("Every source failed to respond."))
    }

    @Test
    func empty() async {
        let sources: [Source] = [source("alpha", titles: [])]

        let match = await LiveMigrationSearcher().search(title: "Tower", in: sources)

        #expect(match == .notFound)
    }

    @Test
    func noSources() async {
        let match = await LiveMigrationSearcher().search(title: "Tower", in: [])

        #expect(match == .notFound)
    }
}
