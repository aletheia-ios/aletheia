//
//  DetailsComposer+SourcesTests.swift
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
@Suite("DetailsComposer.Sources")
struct DetailsComposerSourcesTests {

    private func model(for series: SeriesRecord, in client: DatabaseClient) throws
        -> DetailsComposer.Sources
    {
        let registry = Seed.registry(client)
        let model = DetailsComposer.Sources(registry: registry, database: client)
        let stored = try client.reader.read { db in
            try Seed.stored(series.id!, registry: registry, in: db)
        }
        model.apply(stored)
        return model
    }

    private func seeded(
        _ slugs: [String],
        in client: DatabaseClient
    ) async throws -> (SeriesRecord, [OriginRecord]) {
        try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let source = try Seed.source(in: db)
            let origins = try slugs.enumerated().map { index, slug in
                try Seed.origin(slug, series: series, source: source, priority: index, in: db)
            }
            return (series, origins)
        }
    }

    private func order(of series: SeriesRecord, in client: DatabaseClient) throws -> [String] {
        try client.reader.read { db in
            try OriginRecord
                .filter(OriginRecord.Columns.seriesId == series.id!)
                .order(OriginRecord.Columns.priority)
                .fetchAll(db)
                .map { "\($0.slug):\($0.priority)" }
        }
    }

    private func languageRanks(of series: SeriesRecord, in client: DatabaseClient) throws
        -> [LanguageCode: Int]
    {
        try client.reader.read { db in
            let rows =
                try SeriesLanguagePriorityRecord
                .filter(SeriesLanguagePriorityRecord.Columns.seriesId == series.id!)
                .fetchAll(db)
            return Dictionary(uniqueKeysWithValues: rows.map { ($0.language, $0.priority) })
        }
    }

    @Test
    func markers() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let one = try Seed.source("moe.test.one", in: db)
            let two = try Seed.source("moe.test.two", in: db)
            let first = try Seed.origin("y1YN", series: series, source: one, priority: 0, in: db)
            let second = try Seed.origin("Ockd", series: series, source: one, priority: 1, in: db)
            let lone = try Seed.origin("solo", series: series, source: two, priority: 2, in: db)
            try Seed.chapter(1, origin: first, in: db)
            try Seed.chapter(1, origin: second, in: db)
            try Seed.chapter(1, origin: lone, in: db)
            return series
        }

        let model = try model(for: series, in: client)
        await model.scanlators()

        #expect(model.origins.map(\.marker) == ["y1YN", "Ockd", nil])
        #expect(
            model.origins.map(\.label) == [
                "moe.test.one (y1YN)", "moe.test.one (Ockd)", "moe.test.two",
            ])
        #expect(model.scanlatorOrder.map(\.marker) == ["y1YN", "Ockd", nil])
    }

    @Test
    func promote() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, origins) = try await seeded(["a", "b", "c"], in: client)
        let model = try model(for: series, in: client)

        await model.promote(origins[2].id!.rawValue)

        #expect(try order(of: series, in: client) == ["c:0", "a:1", "b:2"])
    }

    @Test
    func reorder() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, origins) = try await seeded(["a", "b", "c"], in: client)
        let model = try model(for: series, in: client)

        await model.reorder([origins[2].id!.rawValue, origins[1].id!.rawValue])

        #expect(try order(of: series, in: client) == ["c:0", "b:1", "a:2"])
    }

    @Test
    func remove() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, origins) = try await seeded(["a", "b", "c"], in: client)
        try await client.writer.write { db in
            try Seed.chapter(1, origin: origins[1], in: db)
            try Seed.chapter(2, origin: origins[1], in: db)
        }
        let model = try model(for: series, in: client)

        await model.remove(origins[1].id!.rawValue)

        #expect(try order(of: series, in: client) == ["a:0", "c:1"])
        #expect(try await client.reader.read { db in try ChapterRecord.fetchCount(db) } == 0)
    }

    @Test
    func removeLast() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, origins) = try await seeded(["a"], in: client)
        let model = try model(for: series, in: client)

        await model.remove(origins[0].id!.rawValue)

        #expect(try order(of: series, in: client) == ["a:0"])
    }

    @Test
    func languages() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, origins) = try await seeded(["a"], in: client)
        try await client.writer.write { db in
            try Seed.chapter(1, origin: origins[0], language: .korean, in: db)
            try Seed.chapter(1, origin: origins[0], language: .japanese, in: db)
            try Seed.chapter(2, origin: origins[0], language: .japanese, in: db)
            try Seed.chapter(1, origin: origins[0], language: .english, in: db)
        }
        let model = try model(for: series, in: client)

        await model.languages()

        #expect(model.languageOrder.map(\.id) == ["en", "ja", "ko"])
        #expect(model.languageOrder.map(\.chapterCount) == [1, 2, 1])
    }

    @Test
    func reorderLanguages() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, origins) = try await seeded(["a"], in: client)
        try await client.writer.write { db in
            try Seed.chapter(1, origin: origins[0], language: .english, in: db)
            try Seed.chapter(1, origin: origins[0], language: .japanese, in: db)
            try Seed.chapter(1, origin: origins[0], language: .korean, in: db)
        }
        let model = try model(for: series, in: client)

        await model.reorder(languages: ["ko", "en", "ja"])

        #expect(
            try languageRanks(of: series, in: client)
                == [.korean: 0, .english: 1, .chinese: 2, .japanese: 3])
        #expect(model.languageOrder.map(\.id) == ["ko", "en", "ja"])
    }

    @Test
    func reorderSeeds() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, _) = try await seeded(["a"], in: client)
        try await client.writer.write { db in
            _ = try SeriesLanguagePriorityRecord.deleteAll(db)
        }
        let model = try model(for: series, in: client)

        await model.reorder(languages: ["ja", "en"])

        #expect(
            try languageRanks(of: series, in: client)
                == [.japanese: 0, .english: 1, .chinese: 2, .korean: 3])
    }

    @Test
    func scanlators() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, origins) = try await seeded(["a"], in: client)
        try await client.writer.write { db in
            try Seed.chapter(1, origin: origins[0], scanlator: "Cee", in: db)
            try Seed.chapter(2, origin: origins[0], scanlator: "Bee", in: db)
            try Seed.chapter(3, origin: origins[0], scanlator: "Ay", in: db)
        }
        let model = try model(for: series, in: client)

        await model.scanlators()

        #expect(model.scanlatorOrder.map(\.id) == [origins[0].id!.rawValue])
        #expect(model.scanlatorOrder.first?.scanlators.map(\.name) == ["Ay", "Bee", "Cee"])
    }

    @Test
    func reorderScanlators() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, origins) = try await seeded(["a"], in: client)
        let (ay, bee, cee) = try await client.writer.write { db in
            (
                try Seed.chapter(1, origin: origins[0], scanlator: "Ay", in: db).scanlatorId,
                try Seed.chapter(2, origin: origins[0], scanlator: "Bee", in: db).scanlatorId,
                try Seed.chapter(3, origin: origins[0], scanlator: "Cee", in: db).scanlatorId
            )
        }
        let model = try model(for: series, in: client)

        await model.reorder(
            scanlators: [cee.rawValue, ay.rawValue, bee.rawValue], in: origins[0].id!.rawValue)

        let ranks = try await client.reader.read { db in
            try OriginScanlatorPriorityRecord
                .filter(OriginScanlatorPriorityRecord.Columns.originId == origins[0].id!)
                .order(OriginScanlatorPriorityRecord.Columns.priority)
                .fetchAll(db)
        }
        #expect(ranks.map(\.scanlatorId) == [cee, ay, bee])
        #expect(ranks.map(\.priority) == [0, 1, 2])
        #expect(model.scanlatorOrder.first?.scanlators.map(\.name) == ["Cee", "Ay", "Bee"])
    }
}
