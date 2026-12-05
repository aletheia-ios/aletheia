//
//  ReaderOwnersTests.swift
//  Tests
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("ChapterFill")
struct ChapterFillTests {

    @Test
    func normalisedDropsOwnRow() {
        #expect(ChapterFill.normalised(ChapterRecord.ID(rawValue: 7), for: 7) == nil)
    }

    @Test
    func normalisedKeepsOtherRow() {
        #expect(
            ChapterFill.normalised(ChapterRecord.ID(rawValue: 8), for: 7)
                == ChapterRecord.ID(rawValue: 8))
    }

    @Test
    func rowFallsBackToChapter() {
        #expect(ChapterFill.row(nil, for: 7) == ChapterRecord.ID(rawValue: 7))
    }

    @Test
    func actorMatchesStaticRule() async {
        let fill = ChapterFill()

        await fill.set(ChapterRecord.ID(rawValue: 8), for: 7)
        let swapped = await fill.row(for: 7)
        await fill.set(ChapterRecord.ID(rawValue: 7), for: 7)
        let restored = await fill.row(for: 7)

        #expect(swapped == ChapterRecord.ID(rawValue: 8))
        #expect(restored == ChapterRecord.ID(rawValue: 7))
    }
}

@Suite("ReaderConfiguration.Settings")
struct ReaderConfigurationSettingsTests {

    @Test
    func copiesEverySetting() throws {
        let suite = "test.reader.configuration.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ReaderSettings(defaults: defaults)
        settings.dim = 0.3
        settings.grayscale = true
        settings.warmth = -0.2
        settings.keepScreenOn = true
        settings.chromeTint = 0.5
        settings.prefetchCount = 6
        settings.horizontalPadding = 12
        settings.autoScrollSpeed = 400
        settings.autoAdvanceInterval = 7

        let configuration = ReaderConfiguration(settings: settings, mode: .infinite)

        var expected = ReaderConfiguration()
        expected.mode = .infinite
        expected.dim = 0.3
        expected.grayscale = true
        expected.warmth = -0.2
        expected.keepScreenOn = true
        expected.chromeTint = 0.5
        expected.prefetchCount = 6
        expected.horizontalPadding = 12
        expected.autoScrollSpeed = 400
        expected.autoAdvanceInterval = 7
        #expect(configuration == expected)
    }
}

@Suite("ReaderQueries.Joins")
struct ReaderQueriesJoinsTests {

    @Test
    func rankedJoinsBestChapterAndScanlator() {
        let joins = ReaderQueries.chapterJoins(ranked: true)

        #expect(joins.contains("\(BestChapterView.databaseTableName) bc"))
        #expect(joins.contains("\(ScanlatorRecord.databaseTableName) sc"))
        #expect(!joins.contains("\(SourceRecord.Columns.disabled.name) = 0"))
    }

    @Test
    func unrankedSkipsDisabledSources() {
        let joins = ReaderQueries.chapterJoins(ranked: false, enabledSources: true)

        #expect(!joins.contains(" bc "))
        #expect(!joins.contains(" sc "))
        #expect(joins.contains("src.\(SourceRecord.Columns.disabled.name) = 0"))
    }
}
