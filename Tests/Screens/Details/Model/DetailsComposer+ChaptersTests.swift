//
//  DetailsComposer+ChaptersTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@MainActor
@Suite("DetailsComposer.Chapters")
struct DetailsComposerChaptersTests {

    private func load(_ series: SeriesRecord, in client: DatabaseClient) throws
        -> DetailsComposer.Chapters
    {
        let chapters = DetailsComposer.Chapters(database: client)
        chapters.apply(
            try client.reader.read { db in
                try Seed.stored(series.id!, registry: Seed.registry(client), in: db)
            })
        return chapters
    }

    private func row(_ id: Int64, canRead: Bool = true, downloaded: Bool = false)
        -> DetailsComposer.Chapters.Row
    {
        DetailsComposer.Chapters.Row(
            id: id, number: Double(id), title: "", scanlator: "Group", language: .english,
            publishedDate: .distantPast, progress: 0, url: Seed.url, sourceSlug: nil,
            sourceName: nil,
            sourceIcon: nil, canRead: canRead, downloaded: downloaded)
    }

    private func progress(_ number: Double, of series: SeriesRecord, in client: DatabaseClient)
        throws -> [Double]
    {
        try records(number, of: series, in: client).map(\.progress)
    }

    private func records(_ number: Double, of series: SeriesRecord, in client: DatabaseClient)
        throws -> [ChapterRecord]
    {
        try client.reader.read { db in
            let origins =
                try OriginRecord
                .filter(OriginRecord.Columns.seriesId == series.id!.rawValue)
                .fetchAll(db)
                .map(\.id!)
            return
                try ChapterRecord
                .filter(origins.contains(ChapterRecord.Columns.originId))
                .filter(ChapterRecord.Columns.number == number)
                .fetchAll(db)
        }
    }

    private func reload(_ series: SeriesRecord, in client: DatabaseClient) throws -> SeriesRecord {
        try client.reader.read { db in
            try #require(try SeriesRecord.fetchOne(db, key: series.id!.rawValue))
        }
    }

    @Test
    func nextNeedsReadable() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: Seed.source(in: db), in: db)
            try Seed.chapter(1, origin: origin, progress: 0.5, in: db)
            try Seed.chapter(2, origin: origin, in: db)
            return series
        }

        let chapters = try load(series, in: client)

        #expect(chapters.chapters.count == 2)
        #expect(chapters.chapters.allSatisfy { !$0.canRead })
        #expect(chapters.next == nil)
        #expect(chapters.started)
    }

    @Test
    func notStarted() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: Seed.source(in: db), in: db)
            try Seed.chapter(1, origin: origin, in: db)
            try Seed.chapter(2, origin: origin, progress: 0, in: db)
            return series
        }

        let chapters = try load(series, in: client)

        #expect(!chapters.started)
    }

    @Test
    func openStampsEveryOrigin() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let a = try Seed.origin("a", series: series, source: source, in: db)
            let b = try Seed.origin("b", series: series, source: nil, priority: 1, in: db)
            try Seed.chapter(1, origin: a, in: db)
            try Seed.chapter(1, origin: b, in: db)
            try Seed.chapter(2, origin: a, in: db)
            return series
        }
        let chapters = try load(series, in: client)
        let row = try #require(chapters.chapters.first { $0.number == 1 })

        await chapters.open(row)

        let opened = try records(1, of: series, in: client)
        #expect(opened.count == 2)
        #expect(opened.allSatisfy { $0.lastReadDate != nil })
        #expect(try records(2, of: series, in: client).allSatisfy { $0.lastReadDate == nil })
        #expect(try reload(series, in: client).status == .reading)
        #expect(chapters.failure == nil)
    }

    @Test
    func requestSingle() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(in: db)
            try Seed.chapter(
                1, origin: Seed.origin(series: series, source: Seed.source(in: db), in: db),
                progress: 0.5, in: db)
            return series
        }
        let chapters = try load(series, in: client)

        #expect(chapters.request(read: true, numbers: [1]) == nil)
        #expect(chapters.request(read: false, numbers: [1, 1]) == nil)
    }

    @Test
    func requestCounts() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: Seed.source(in: db), in: db)
            try Seed.chapter(1, origin: origin, progress: 0.5, in: db)
            try Seed.chapter(2, origin: origin, progress: 1, in: db)
            try Seed.chapter(3, origin: origin, in: db)
            return series
        }
        let chapters = try load(series, in: client)

        let read = try #require(chapters.request(read: true, numbers: [1, 2, 3, 3]))
        let unread = try #require(chapters.request(read: false, numbers: [1, 2, 3, 3]))

        #expect(read.scope == 3)
        #expect(Set(read.numbers) == [1, 2, 3])
        #expect(read.affected == 1)
        #expect(unread.scope == 3)
        #expect(unread.affected == 2)
    }

    @Test
    func markRead() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, link) = try await client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let a = try Seed.origin("a", series: series, source: source, in: db)
            let b = try Seed.origin("b", series: series, source: nil, priority: 1, in: db)
            try Seed.chapter(1, origin: a, progress: 0.4, in: db)
            try Seed.chapter(1, origin: b, in: db)
            try Seed.chapter(2, origin: b, in: db)
            try Seed.chapter(3, origin: a, in: db)
            var link = SeriesTrackerRecord(
                seriesId: series.id!, tracker: .anilist, remoteId: 1, remoteTitle: "",
                remoteStatus: .reading, remoteProgress: 0)
            try link.insert(db)
            return (series, link)
        }
        let chapters = try load(series, in: client)

        await chapters.mark(read: true, numbers: [1, 2, 2])

        #expect(try progress(1, of: series, in: client) == [1, 1])
        #expect(try progress(2, of: series, in: client) == [1])
        #expect(try progress(3, of: series, in: client) == [0])
        let queued = try await client.reader.read { db in
            try #require(try SeriesTrackerRecord.fetchOne(db, key: link.id!.rawValue))
        }
        #expect(queued.pendingProgress == 2)
        #expect(chapters.failure == nil)
    }

    @Test
    func markUnread() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            let series = try Seed.series(in: db)
            let a = try Seed.origin("a", series: series, source: nil, in: db)
            let b = try Seed.origin("b", series: series, source: nil, priority: 1, in: db)
            try Seed.chapter(1, origin: a, progress: 1, in: db)
            try Seed.chapter(1, origin: b, progress: 0.5, in: db)
            try Seed.chapter(2, origin: a, progress: 1, in: db)
            return series
        }
        let chapters = try load(series, in: client)

        await chapters.mark(read: false, numbers: [1])

        #expect(try progress(1, of: series, in: client) == [0, 0])
        #expect(try progress(2, of: series, in: client) == [1])
    }

    @Test
    func preferencesPersist() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in try Seed.series(in: db) }
        let chapters = try load(series, in: client)

        await chapters.set(sort: .dateNewest)
        await chapters.show(all: true)
        await chapters.set(numbering: .whole)

        let stored = try reload(series, in: client)
        #expect(stored.chapterSort == .dateNewest)
        #expect(stored.showAllChapters)
        #expect(stored.numbering == .whole)
    }

    @Test
    func readTargetsListedRows() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(in: db)
            try Seed.chapter(
                1, origin: Seed.origin(series: series, source: Seed.source(in: db), in: db), in: db)
            return series
        }
        let chapters = try load(series, in: client)
        let row = try #require(chapters.chapters.first)
        let stranger = self.row(row.id + 1_000)

        let listed = chapters.read(row)
        let unlisted = chapters.read(stranger)

        #expect(
            listed
                == DetailsComposer.Chapters.Target(
                    seriesId: series.id!, chapterId: ChapterRecord.ID(rawValue: row.id)))
        #expect(unlisted == nil)
    }

    @Test
    func sliceListed() {
        let rows = [row(1), row(2), row(3)]

        let above = DetailsComposer.Chapters.slice(above: rows[1], in: rows)
        let below = DetailsComposer.Chapters.slice(below: rows[1], in: rows)

        #expect(above.map(\.id) == [1, 2])
        #expect(below.map(\.id) == [2, 3])
    }

    @Test
    func sliceMissing() {
        let rows = [row(1), row(2)]
        let missing = row(9)

        let above = DetailsComposer.Chapters.slice(above: missing, in: rows)
        let below = DetailsComposer.Chapters.slice(below: missing, in: rows)

        #expect(above.map(\.id) == [9])
        #expect(below.map(\.id) == [9])
    }

    @Test(
        arguments: [
            (Int64?.some(10), true, Array(10...13)),
            (10, false, Array((10...13).reversed())),
            (19, true, Array(17...20)),
            (2, false, Array((2...5).reversed())),
            (2, true, Array(2...5)),
            (nil, true, Array(1...4)),
            (99, false, Array((17...20).reversed())),
        ] as [(Int64?, Bool, [Int64])])
    func preview(from id: Int64?, ascending: Bool, expected: [Int64]) {
        let rows = (1...20).map { row(Int64($0)) }
        let sorted = ascending ? rows : rows.reversed()

        let window = DetailsComposer.Chapters.preview(
            sorted, from: id, ascending: ascending, limit: 4)

        #expect(sorted[window].map(\.id) == expected)
    }

    @Test
    func previewShort() {
        let rows = [row(1), row(2)]

        let window = DetailsComposer.Chapters.preview(rows, from: 2, ascending: true, limit: 4)

        #expect(rows[window].map(\.id) == [1, 2])
    }

    @Test(
        arguments: [
            (Int64?.some(5), [3, 5, 7], Int64?.some(5)),
            (5, [3, 6, 9], 6),
            (5, [1, 2, 3], nil),
            (nil, [1, 2, 3], nil),
            (99, [1, 2, 3], nil),
        ] as [(Int64?, [Int64], Int64?)])
    func anchor(from id: Int64?, visible: [Int64], expected: Int64?) {
        let all = (1...10).map { row(Int64($0)) }
        let shown = visible.map { row($0) }

        let anchor = DetailsComposer.Chapters.anchor(id, in: all, visible: shown)

        #expect(anchor == expected)
    }

    @Test
    func enqueueable() {
        let rows = [
            row(1), row(2, canRead: false), row(3, downloaded: true),
            row(4, canRead: false, downloaded: true),
        ]

        let queued = DetailsComposer.Chapters.enqueueable(rows)

        #expect(queued.map(\.id) == [1])
    }

    @Test
    func downloadCounts() throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, finishedFile) = try client.writer.write { db in
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: Seed.source(in: db), in: db)
            let finishedFile = try Seed.chapter(1, origin: origin, progress: 1, path: "1", in: db)
            try Seed.chapter(2, origin: origin, progress: 1, in: db)
            try Seed.chapter(3, origin: origin, progress: 0.5, path: "3", in: db)
            try Seed.chapter(4, origin: origin, in: db)
            return (series, finishedFile)
        }

        let chapters = try load(series, in: client)

        #expect(chapters.unreadToDownload == 1)
        #expect(chapters.toDownload == 2)
        #expect(chapters.downloadedCount == 2)
        #expect(chapters.readDownloads == [finishedFile.id!])
    }
}
