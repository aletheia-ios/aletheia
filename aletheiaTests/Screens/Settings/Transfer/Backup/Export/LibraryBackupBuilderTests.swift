//
//  LibraryBackupBuilderTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing
@testable import aletheia

@Suite("LibraryBackupBuilder")
struct LibraryBackupBuilderTests {

    private let readDate = Date(timeIntervalSince1970: 1_700_000_000)

    private func export(_ client: DatabaseClient) async throws -> LibraryBackup {
        try LibraryBackupCodec.decode(LibraryBackupCodec.encode(await LibraryBackupBuilder.build(database: client)))
    }

    @Test
    func onlyLibrary() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            try Seed.series(title: "Kept", in: db)
            try Seed.series(title: "Browsed", inLibrary: false, in: db)
        }

        let backup = try await export(client)

        #expect(backup.series.map(\.preferredTitle) == ["Kept"])
    }

    @Test
    func progress() async throws {
        let client = try DatabaseClient(inMemory: ())
        let readDate = readDate
        try await client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(title: "Read", configure: { $0.lastReadDate = readDate }, in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            var chapter = try Seed.chapter(3, origin: origin, progress: 0.75, in: db)
            chapter.lastReadDate = readDate
            try chapter.update(db)
        }

        let entry = try #require(try await export(client).series.first)

        let chapter = try #require(entry.origins.first?.chapters.first)
        #expect(entry.lastReadDate == Int64(readDate.timeIntervalSince1970))
        #expect(chapter.number == 3)
        #expect(chapter.progress == 0.75)
        #expect(chapter.lastReadDate == Int64(readDate.timeIntervalSince1970))
    }

    @Test(arguments: ChapterNumbering.allCases)
    func showHalfChapters(numbering: ChapterNumbering) async throws {
        let client = try DatabaseClient(inMemory: ())
        _ = try await client.writer.write { db in
            try Seed.series(configure: { $0.numbering = numbering }, in: db)
        }

        let entry = try #require(try await export(client).series.first)

        #expect(entry.numbering == numbering.rawValue)
        #expect(entry.showHalfChapters == (numbering != .whole))
    }

    @Test
    func referencedSources() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let used = try Seed.source("moe.test.used", in: db)
            try Seed.source("moe.test.unused", in: db)
            let browsedOnly = try Seed.source("moe.test.browsed", in: db)

            let kept = try Seed.series(in: db)
            try Seed.origin(series: kept, source: used, in: db)
            let browsed = try Seed.series(inLibrary: false, in: db)
            try Seed.origin(series: browsed, source: browsedOnly, in: db)
        }

        let backup = try await export(client)

        #expect(backup.sources.map(\.slug) == ["moe.test.used"])
        #expect(backup.series.first?.origins.map(\.sourceSlug) == ["moe.test.used"])
    }

    @Test
    func collections() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            var reading = try Seed.collection("Reading", in: db)
            reading.hideFromHome = true
            try reading.update(db)
            try Seed.collection("Empty", in: db)
            try Seed.member(Seed.series(in: db), of: reading, in: db)
        }

        let backup = try await export(client)

        #expect(backup.series.first?.collections == ["Reading"])
        #expect(backup.collectionSettings.map(\.name).sorted() == ["Empty", "Reading"])
        #expect(backup.collectionSettings.first { $0.name == "Reading" }?.hideFromHome == true)
    }

    @Test
    func disconnectedOriginSurvivesExport() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let series = try Seed.series(title: "Orphan", in: db)
            let origin = try Seed.origin("orphan", series: series, source: nil, in: db)
            try Seed.chapter(1, origin: origin, progress: 1, in: db)
        }

        let entry = try #require(try await export(client).series.first)

        #expect(entry.preferredTitle == "Orphan")
        #expect(entry.origins.map(\.seriesSlug) == ["orphan"])
        #expect(entry.origins.first?.sourceSlug == "")
        #expect(entry.origins.first?.chapters.first?.progress == 1)
    }

    @Test
    func summaryMatchesDecoded() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let reading = try Seed.collection("Reading", in: db)
            try Seed.collection("Empty", in: db)

            let source = try Seed.source(in: db)
            let series = try Seed.series(in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            try Seed.chapter(1, origin: origin, in: db)
            try Seed.chapter(2, origin: origin, in: db)
            try Seed.member(series, of: reading, in: db)
        }

        let summary = try await LibraryBackupBuilder.summary(database: client)
        let decoded = LibraryBackupSummary(decoding: try await export(client))

        #expect(summary.seriesCount == decoded.seriesCount)
        #expect(summary.chapterCount == decoded.chapterCount)
        #expect(summary.collectionCount == decoded.collectionCount)
    }
}
