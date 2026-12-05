//
//  SeriesFTS5ViewTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("SeriesFTS5View")
struct SeriesFTS5ViewTests {

    private func search(_ text: String, in db: Database) throws -> Set<Int64> {
        guard let pattern = FTS5Pattern(matchingAllPrefixesIn: text) else { return [] }
        return try Set(
            Int64.fetchAll(
                db,
                sql:
                    "SELECT rowid FROM \(SeriesFTS5View.databaseTableName) WHERE \(SeriesFTS5View.databaseTableName) MATCH ?",
                arguments: [pattern]))
    }

    private func title(of series: SeriesRecord, in db: Database) throws -> TitleRecord {
        try #require(
            try TitleRecord.filter(TitleRecord.Columns.seriesId == series.id!.rawValue).fetchOne(db)
        )
    }

    @Test
    func insertTitle() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(title: "Solo Leveling", in: db)
            try Seed.series(title: "Tower of God", in: db)

            let found = try search("solo", in: db)

            #expect(found == [series.id!.rawValue])
        }
    }

    @Test
    func updateTitle() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(title: "Solo Leveling", in: db)
            var record = try title(of: series, in: db)

            record.value = "Omniscient Reader"
            try record.update(db)

            #expect(try search("solo", in: db).isEmpty)
            #expect(try search("omniscient", in: db) == [series.id!.rawValue])
        }
    }

    @Test
    func deleteTitle() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(title: "Solo Leveling", in: db)

            try title(of: series, in: db).delete(db)

            #expect(try search("solo", in: db).isEmpty)
        }
    }

    @Test
    func deleteSeries() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(title: "Solo Leveling", in: db)

            try series.delete(db)

            let count = try Int.fetchOne(
                db, sql: "SELECT COUNT(*) FROM \(SeriesFTS5View.databaseTableName) WHERE rowid = ?",
                arguments: [series.id!.rawValue])
            #expect(count == 0)
        }
    }

    @Test
    func reindex() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let from = try Seed.series(title: "Solo Leveling", in: db)
            let to = try Seed.series(title: "Tower of God", in: db)
            _ =
                try TitleRecord
                .filter(TitleRecord.Columns.seriesId == from.id!)
                .updateAll(db, TitleRecord.Columns.seriesId.set(to: to.id!))

            try SeriesFTS5View.reindex([from.id!, to.id!], in: db)

            #expect(try search("solo", in: db) == [to.id!.rawValue])
        }
    }

    @Test
    func diacritics() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(title: "Sh\u{14D}nen Hero", in: db)

            let found = try search("Shonen", in: db)

            #expect(found == [series.id!.rawValue])
        }
    }
}
