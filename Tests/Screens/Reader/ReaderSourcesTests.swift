//
//  ReaderSourcesTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import Foundation
import Tagged
import Testing

@testable import Aletheia

@MainActor
@Suite("ReaderSources")
struct ReaderSourcesTests {
    private func sources() throws -> ReaderSources {
        let client = try DatabaseClient(inMemory: ())
        return ReaderSources(
            database: client,
            registry: Compositor.Registry(sources: [], database: client),
            seriesId: SeriesRecord.ID(rawValue: 1))
    }

    private func options(_ ids: [Int64]) -> [ChapterSlot.Option] {
        let rows = ids.map { id in
            ChapterSlot.Row(
                id: id, originId: id, number: 1, title: "", scanlator: "Group\(id)",
                language: .english,
                publishedDate: .distantPast, progress: 0, path: nil, slug: "c\(id)",
                originSlug: "o\(id)",
                sourceSlug: nil, sourceName: nil)
        }
        return ChapterSlot.group(rows) { _ in nil }.flatMap(\.options)
    }

    @Test
    func untouchedChapterUsesItsOwnRow() throws {
        let sources = try sources()

        #expect(sources.activeRow(for: 7) == ChapterRecord.ID(rawValue: 7))
        #expect(sources.fills.isEmpty)
    }

    @Test
    func swapToOtherRowIsRecorded() async throws {
        let sources = try sources()
        let other = try #require(options([7, 8]).first { $0.id.rawValue == 8 })

        let swapped = await sources.swap(to: other, for: 7)

        #expect(swapped)
        #expect(sources.activeRow(for: 7) == other.id)
        #expect(sources.fills[7] == other.id)
        #expect(await sources.fill.row(for: 7) == other.id)
    }

    @Test
    func swapToActiveRowChangesNothing() async throws {
        let sources = try sources()
        let own = try #require(options([7, 8]).first { $0.id.rawValue == 7 })

        let swapped = await sources.swap(to: own, for: 7)

        #expect(!swapped)
        #expect(sources.fills.isEmpty)
        #expect(await sources.fill.row(for: 7) == ChapterRecord.ID(rawValue: 7))
    }

    @Test
    func swapBackToOwnRowDropsTheFill() async throws {
        let sources = try sources()
        let all = options([7, 8])
        let own = try #require(all.first { $0.id.rawValue == 7 })
        let other = try #require(all.first { $0.id.rawValue == 8 })
        _ = await sources.swap(to: other, for: 7)

        let swapped = await sources.swap(to: own, for: 7)

        #expect(swapped)
        #expect(sources.fills[7] == nil)
        #expect(sources.activeRow(for: 7) == own.id)
        #expect(await sources.fill.row(for: 7) == own.id)
    }

    @Test
    func swapTwiceToSameRowReportsOnce() async throws {
        let sources = try sources()
        let other = try #require(options([7, 8]).first { $0.id.rawValue == 8 })

        let first = await sources.swap(to: other, for: 7)
        let second = await sources.swap(to: other, for: 7)

        #expect(first)
        #expect(!second)
    }
}
