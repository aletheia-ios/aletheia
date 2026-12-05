//
//  SeriesRecord+MatchingTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite("SeriesRecord+Matching")
struct SeriesRecordMatchingTests {

    private let slug = "moe.test.source"

    private func stub(_ slug: String, _ title: String) -> SeriesStub {
        SeriesStub(slug: slug, title: title, cover: nil)
    }

    private func match(
        _ stubs: [SeriesStub], from source: String? = nil, in client: DatabaseClient
    ) throws -> [SeriesMatch] {
        let source = source ?? slug
        return try client.reader.read { db in try SeriesRecord.match(stubs, from: source, in: db) }
    }

    @Test
    func slugInLibrary() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { [slug] db in
            let source = try Seed.source(slug, in: db)
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.origin("alpha", series: series, source: source, in: db)
            return series
        }

        let matches = try match([stub("alpha", "Something Else")], in: client)

        #expect(matches == [SeriesMatch(outcome: .inLibrary(series.id!), existing: nil)])
    }

    @Test
    func slugOutsideLibrary() throws {
        let client = try DatabaseClient(inMemory: ())
        let (browsed, held) = try client.writer.write { [slug] db in
            let source = try Seed.source(slug, in: db)
            let browsed = try Seed.series(title: "Alpha", inLibrary: false, in: db)
            try Seed.origin("alpha", series: browsed, source: source, in: db)
            return (browsed, try Seed.series(title: "Alpha", in: db))
        }

        let matches = try match([stub("alpha", "Alpha")], in: client)

        #expect(matches == [SeriesMatch(outcome: .candidates([held.id!]), existing: browsed.id!)])
    }

    @Test
    func titleCaseInsensitive() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { [slug] db in
            try Seed.source(slug, in: db)
            return try Seed.series(title: "Solo Leveling", in: db)
        }

        let matches = try match([stub("x", "SOLO leveling")], in: client)

        #expect(matches == [SeriesMatch(outcome: .candidates([series.id!]), existing: nil)])
    }

    @Test
    func titleOutsideLibrary() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { [slug] db in
            try Seed.source(slug, in: db)
            try Seed.series(title: "Alpha", inLibrary: false, in: db)
        }

        let matches = try match([stub("x", "Alpha")], in: client)

        #expect(matches == [SeriesMatch(outcome: .unmatched, existing: nil)])
    }

    @Test
    func unknownSource() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in try Seed.series(title: "Alpha", in: db) }

        let matches = try match([stub("alpha", "Alpha")], from: "moe.missing", in: client)

        #expect(matches == [SeriesMatch(outcome: .candidates([series.id!]), existing: nil)])
    }

    @Test
    func order() throws {
        let client = try DatabaseClient(inMemory: ())
        let (alpha, beta) = try client.writer.write { [slug] db in
            let source = try Seed.source(slug, in: db)
            let alpha = try Seed.series(title: "Alpha", in: db)
            let beta = try Seed.series(title: "Beta", in: db)
            try Seed.origin("beta", series: beta, source: source, in: db)
            return (alpha, beta)
        }

        let matches = try match(
            [stub("z", "Nothing"), stub("beta", "?"), stub("y", "alpha")], in: client)

        #expect(
            matches == [
                SeriesMatch(outcome: .unmatched, existing: nil),
                SeriesMatch(outcome: .inLibrary(beta.id!), existing: nil),
                SeriesMatch(outcome: .candidates([alpha.id!]), existing: nil),
            ])

        let none = try match([], in: client)

        #expect(none.isEmpty)
    }

    @Test
    func collationAgreesWithLookup() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { [slug] db in
            try Seed.source(slug, in: db)
            return try Seed.series(title: "Stra\u{DF}e", in: db)
        }
        let collated = try client.reader.read { db in
            try TitleRecord.filter(TitleRecord.Columns.value == "STRASSE").fetchCount(db)
        }
        try #require(collated == 1)

        let matches = try match([stub("x", "STRASSE")], in: client)

        #expect(matches == [SeriesMatch(outcome: .candidates([series.id!]), existing: nil)])
    }
}
