//
//  HomeViewModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("HomeViewModel")
struct HomeViewModelTests {

    private static let day: TimeInterval = 86_400
    private static let added = Date(timeIntervalSince1970: 1_767_571_200)

    @discardableResult
    private nonisolated static func series(
        _ title: String, inLibrary: Bool = true, source: SourceRecord, in db: Database
    ) throws -> (SeriesRecord, OriginRecord) {
        let series = try Seed.series(
            title: title, inLibrary: inLibrary, configure: { $0.addedDate = added }, in: db)
        return (series, try Seed.origin(title.lowercased(), series: series, source: source, in: db))
    }

    @discardableResult
    private nonisolated static func chapter(
        _ number: Double, of origin: OriginRecord, days: Double, progress: Double = 0,
        in db: Database
    ) throws -> ChapterRecord {
        var chapter = try Seed.chapter(number, origin: origin, progress: progress, in: db)
        chapter.publishedDate = added.addingTimeInterval(days * day)
        try chapter.update(db)
        return chapter
    }

    @Test
    func updatingCountsNewUnread() throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, first) = try client.writer.write { db in
            let (series, origin) = try Self.series("Alpha", source: try Seed.source(in: db), in: db)
            let first = try Self.chapter(1, of: origin, days: -1, in: db)
            try Self.chapter(2, of: origin, days: 1, in: db)
            try Self.chapter(3, of: origin, days: 2, in: db)
            try Self.chapter(4, of: origin, days: 3, progress: 1, in: db)
            return (series, first)
        }

        let rows = try client.reader.read { db in
            try HomeViewModel.updating(excluded: [], limit: 5, canRead: { _ in true }, in: db)
        }

        #expect(rows.count == 1)
        #expect(rows.first?.entry.seriesId == series.id!.rawValue)
        #expect(rows.first?.count == 2)
        #expect(rows.first?.latest == Self.added.addingTimeInterval(2 * Self.day))
        #expect(rows.first?.target == .start(chapterId: try #require(first.id), number: 1))
    }

    @Test
    func updatingDetailsMatchRichful() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let (series, origin) = try Self.series("Alpha", source: try Seed.source(in: db), in: db)
            try Self.chapter(1, of: origin, days: -1, progress: 1, in: db)
            try Self.chapter(2, of: origin, days: 1, in: db)
            try Self.chapter(3, of: origin, days: 2, in: db)
            let author = try AuthorRecord.findOrCreate(
                AuthorRecord(id: nil, name: "Writer"), in: db)
            var credit = SeriesAuthorRecord(seriesId: series.id!, authorId: author.id!)
            try credit.insert(db)
            return series
        }

        let (rows, rich) = try client.reader.read { db in
            (
                try HomeViewModel.updating(excluded: [], limit: 5, canRead: { _ in true }, in: db),
                try RichfulEntryView
                    .filter(RichfulEntryView.Columns.seriesId == series.id!.rawValue)
                    .fetchOne(db)
            )
        }

        let row = try #require(rows.first)
        #expect(row.totalChapters == 3)
        #expect(row.readChapters == 1)
        #expect(row.totalChapters == rich?.totalChapterCount)
        #expect(row.readChapters == rich?.readChapterCount)
        #expect(row.authors == "Writer")
    }

    @Test
    func updatingOrderAndLimit() throws {
        let client = try DatabaseClient(inMemory: ())
        let (a, b) = try client.writer.write { db in
            let source = try Seed.source(in: db)
            let (a, oa) = try Self.series("Alpha", source: source, in: db)
            let (b, ob) = try Self.series("Beta", source: source, in: db)
            let (_, oc) = try Self.series("Gamma", source: source, in: db)
            try Self.chapter(1, of: oa, days: 3, in: db)
            try Self.chapter(1, of: ob, days: 2, in: db)
            try Self.chapter(1, of: oc, days: 1, in: db)
            return (a, b)
        }

        let rows = try client.reader.read { db in
            try HomeViewModel.updating(excluded: [], limit: 2, canRead: { _ in true }, in: db)
        }

        #expect(rows.map(\.entry.seriesId) == [a.id!.rawValue, b.id!.rawValue])
    }

    @Test
    func updatingExcluded() throws {
        let client = try DatabaseClient(inMemory: ())
        let (a, b, c) = try client.writer.write { db in
            let source = try Seed.source(in: db)
            let (a, oa) = try Self.series("Alpha", source: source, in: db)
            let (b, ob) = try Self.series("Beta", source: source, in: db)
            let (c, oc) = try Self.series("Gamma", source: source, in: db)
            try Self.chapter(1, of: oa, days: 3, in: db)
            try Self.chapter(1, of: ob, days: 2, in: db)
            try Self.chapter(1, of: oc, days: 1, in: db)
            return (a, b, c)
        }

        let rows = try client.reader.read { db in
            try HomeViewModel.updating(
                excluded: [a.id!.rawValue], limit: 2, canRead: { _ in true }, in: db)
        }

        #expect(rows.map(\.entry.seriesId) == [b.id!.rawValue, c.id!.rawValue])
    }

    @Test
    func updatingLibraryOnly() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let (_, origin) = try Self.series(
                "Alpha", inLibrary: false, source: try Seed.source(in: db), in: db)
            try Self.chapter(1, of: origin, days: 1, in: db)
        }

        let rows = try client.reader.read { db in
            try HomeViewModel.updating(excluded: [], limit: 5, canRead: { _ in true }, in: db)
        }

        #expect(rows.isEmpty)
    }

    @Test
    func updatingCanRead() throws {
        let client = try DatabaseClient(inMemory: ())
        let readable = try client.writer.write { db in
            let (readable, ra) = try Self.series(
                "Alpha", source: try Seed.source("moe.test.a", in: db), in: db)
            let (_, rb) = try Self.series(
                "Beta", source: try Seed.source("moe.test.b", in: db), in: db)
            try Self.chapter(1, of: ra, days: 1, in: db)
            try Self.chapter(1, of: rb, days: 2, in: db)
            return readable
        }
        var asked: Set<String?> = []

        let rows = try client.reader.read { db in
            try HomeViewModel.updating(
                excluded: [], limit: 5,
                canRead: {
                    asked.insert($0)
                    return $0 == "moe.test.a"
                }, in: db)
        }

        #expect(rows.map(\.entry.seriesId) == [readable.id!.rawValue])
        #expect(asked == ["moe.test.a", "moe.test.b"])
    }

    @Test
    func markNewReadClearsOnlyNew() throws {
        let client = try DatabaseClient(inMemory: ())
        let (a, b, older) = try client.writer.write { db in
            let source = try Seed.source(in: db)
            let (a, oa) = try Self.series("Alpha", source: source, in: db)
            let (b, ob) = try Self.series("Beta", source: source, in: db)
            let older = try Self.chapter(1, of: oa, days: -1, in: db)
            try Self.chapter(2, of: oa, days: 1, in: db)
            try Self.chapter(3, of: oa, days: 2, in: db)
            try Self.chapter(1, of: ob, days: 1, in: db)
            return (a, b, older)
        }

        try client.writer.write { db in try HomeViewModel.markNewRead([a.id!], in: db) }

        let (rows, olderProgress) = try client.reader.read { db in
            (
                try HomeViewModel.updating(excluded: [], limit: 5, canRead: { _ in true }, in: db),
                try ChapterRecord.fetchOne(db, key: older.id!)?.progress
            )
        }
        #expect(rows.map(\.entry.seriesId) == [b.id!.rawValue])
        #expect(olderProgress == 0)
    }

    @Test
    func activityWindow() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let (_, origin) = try Self.series("Alpha", source: source, in: db)
            try Self.chapter(1, of: origin, days: -1, in: db)
            try Self.chapter(2, of: origin, days: 1, in: db)
            try Self.chapter(3, of: origin, days: 5, in: db)
            try Self.chapter(4, of: origin, days: 6, progress: 1, in: db)
            let (_, outside) = try Self.series("Beta", inLibrary: false, source: source, in: db)
            try Self.chapter(1, of: outside, days: 5, in: db)
        }

        let dates = try client.reader.read { db in
            try HomeViewModel.activity(
                excluded: [], since: Self.added.addingTimeInterval(2 * Self.day), in: db)
        }

        #expect(
            Set(dates) == [
                Self.added.addingTimeInterval(5 * Self.day),
                Self.added.addingTimeInterval(6 * Self.day),
            ])
    }

    @Test
    func activityExcluded() throws {
        let client = try DatabaseClient(inMemory: ())
        let hidden = try client.writer.write { db in
            let source = try Seed.source(in: db)
            let (hidden, oa) = try Self.series("Alpha", source: source, in: db)
            let (_, ob) = try Self.series("Beta", source: source, in: db)
            try Self.chapter(1, of: oa, days: 1, in: db)
            try Self.chapter(1, of: ob, days: 2, in: db)
            return hidden
        }

        let dates = try client.reader.read { db in
            try HomeViewModel.activity(excluded: [hidden.id!.rawValue], since: Self.added, in: db)
        }

        #expect(dates == [Self.added.addingTimeInterval(2 * Self.day)])
    }
}
