//
//  SeriesEventRecordTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 12/10/2026.
//

import Foundation
import GRDB
import Tagged
import Testing
@testable import aletheia

@Suite("SeriesEventRecord")
struct SeriesEventRecordTests {

    private func link(
        _ kind: SeriesEventRecord.Kind, _ series: SeriesRecord.ID, to related: SeriesRecord.ID,
        in db: Database
    ) throws {
        var event = SeriesEventRecord(
            kind: kind, seriesId: series, seriesTitle: "", status: .planning, relatedId: related)
        try event.insert(db)
    }

    private func id(_ raw: Int64) -> SeriesRecord.ID {
        SeriesRecord.ID(rawValue: raw)
    }

    @Test
    func records() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            try Seed.series(title: "Alpha", configure: { $0.status = .reading }, in: db)
        }
        let date = Date(timeIntervalSince1970: 1_767_571_200)

        try client.writer.write { db in
            try SeriesEventRecord.record(.added, for: series.id!, at: date, in: db)
        }

        let events = try client.reader.read { try SeriesEventRecord.fetchAll($0) }
        #expect(events.count == 1)
        #expect(events.first?.kind == .added)
        #expect(events.first?.seriesTitle == "Alpha")
        #expect(events.first?.status == .reading)
        #expect(events.first?.relatedId == nil)
        #expect(events.first?.occurredDate == date)
        #expect(events.first?.localDayKey == date.localDayKey)
    }

    @Test
    func missing() throws {
        let client = try DatabaseClient(inMemory: ())

        try client.writer.write { db in
            try SeriesEventRecord.record(.added, for: id(42), in: db)
        }

        #expect(try client.reader.read { try SeriesEventRecord.fetchCount($0) } == 0)
    }

    @Test
    func lineage() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            try link(.merged, id(1), to: id(2), in: db)
            try link(.reset, id(2), to: id(3), in: db)
        }

        let ids = try client.reader.read { try SeriesEventRecord.lineage(of: id(1), in: $0) }

        #expect(Set(ids) == [id(1), id(2), id(3)])
    }

    @Test
    func cycle() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            try link(.merged, id(1), to: id(2), in: db)
            try link(.merged, id(2), to: id(1), in: db)
        }

        let ids = try client.reader.read { try SeriesEventRecord.lineage(of: id(1), in: $0) }

        #expect(Set(ids) == [id(1), id(2)])
    }

    @Test
    func split() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            try link(.split, id(1), to: id(2), in: db)
        }

        let ids = try client.reader.read { try SeriesEventRecord.lineage(of: id(1), in: $0) }

        #expect(ids == [id(1)])
    }

    @Test
    func absorbed() throws {
        let client = try DatabaseClient(inMemory: ())
        let live = try client.writer.write { db in
            let live = try Seed.series(title: "Live", in: db).id!
            try link(.merged, live, to: id(900), in: db)
            try link(.reset, id(900), to: id(901), in: db)
            return live
        }

        let absorbed = try client.reader.read { try SeriesEventRecord.absorbed(in: $0) }

        #expect(absorbed == [id(900): live, id(901): live])
    }

    @Test
    func roots() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            try link(.merged, id(1), to: id(2), in: db)
        }

        let lineage = try client.reader.read {
            try SeriesEventRecord.lineage(of: [id(1), id(5)], in: $0)
        }

        #expect(Set(lineage[id(1)] ?? []) == [id(1), id(2)])
        #expect(lineage[id(5)] == [id(5)])
    }
}
