//
//  EntryViewTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("EntryView")
struct EntryViewTests {

    private func entry(for series: SeriesRecord, in db: Database) throws -> EntryView {
        try #require(
            try EntryView.filter(EntryView.Columns.seriesId == series.id!.rawValue).fetchOne(db))
    }

    @discardableResult
    private func metadataTitle(_ value: String, origin: OriginRecord, in db: Database) throws
        -> TitleRecord
    {
        var metadata = MetadataRecord(
            seriesId: origin.seriesId, originId: origin.id, supplier: origin.slug, synopsis: "",
            classification: .Unknown, publication: .Unknown)
        try metadata.insert(db)
        var title = TitleRecord(
            id: nil, seriesId: origin.seriesId, metadataId: metadata.id, value: value)
        try title.insert(db)
        return title
    }

    @Test
    func titlePreferred() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(title: "Picked", in: db)
            try metadataTitle(
                "Primary", origin: Seed.origin(series: series, source: source, in: db), in: db)

            let row = try entry(for: series, in: db)

            #expect(row.title == "Picked")
        }
    }

    @Test
    func titlePrimaryOrigin() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            var loose = TitleRecord(id: nil, seriesId: series.id!, metadataId: nil, value: "Loose")
            try loose.insert(db)
            try metadataTitle(
                "Primary", origin: Seed.origin(series: series, source: source, in: db), in: db)

            let row = try entry(for: series, in: db)

            #expect(row.title == "Primary")
        }
    }

    @Test
    func titleAnyThenEmpty() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let bare = try Seed.series(in: db)
            let loose = try Seed.series(in: db)
            var title = TitleRecord(id: nil, seriesId: loose.id!, metadataId: nil, value: "Loose")
            try title.insert(db)

            let bareRow = try entry(for: bare, in: db)
            let looseRow = try entry(for: loose, in: db)

            #expect(bareRow.title == "")
            #expect(looseRow.title == "Loose")
        }
    }

    @Test(arguments: [true, false])
    func primarySkipsUnavailable(disconnected: Bool) throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let dead = try Seed.source("dead", disabled: true, in: db)
            let live = try Seed.source("live", in: db)
            let series = try Seed.series(in: db)
            let unavailable = try Seed.origin(
                "a", series: series, source: disconnected ? nil : dead, priority: 0, in: db)
            let available = try Seed.origin("b", series: series, source: live, priority: 1, in: db)
            try metadataTitle("Dead", origin: unavailable, in: db)
            try metadataTitle("Live", origin: available, in: db)

            let row = try entry(for: series, in: db)

            #expect(row.title == "Live")
            #expect(row.sourceId == live.id?.rawValue)
            #expect(row.slug == "b")
        }
    }

    @Test
    func unreadCount() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let live = try Seed.source("live", in: db)
            let dead = try Seed.source("dead", disabled: true, in: db)
            let series = try Seed.series(configure: { $0.numbering = .whole }, in: db)
            let a = try Seed.origin("a", series: series, source: live, priority: 0, in: db)
            let b = try Seed.origin("b", series: series, source: live, priority: 1, in: db)
            let c = try Seed.origin("c", series: series, source: dead, priority: 2, in: db)
            try Seed.chapter(1, origin: a, progress: 1, in: db)
            try Seed.chapter(1, origin: b, in: db)
            try Seed.chapter(2, origin: a, in: db)
            try Seed.chapter(2.5, origin: a, in: db)
            try Seed.chapter(3, origin: c, in: db)

            let row = try entry(for: series, in: db)

            #expect(row.unreadCount == 1)
        }
    }

    @Test
    func oneRowPerSeries() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            try Seed.origin("a", series: series, source: source, priority: 0, in: db)
            try Seed.origin("b", series: series, source: source, priority: 0, in: db)

            let count = try EntryView.filter(EntryView.Columns.seriesId == series.id!.rawValue)
                .fetchCount(db)

            #expect(count == 1)
        }
    }
}
