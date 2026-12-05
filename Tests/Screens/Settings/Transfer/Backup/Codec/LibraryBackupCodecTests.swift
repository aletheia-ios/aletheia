//
//  LibraryBackupCodecTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import SwiftProtobuf
import Testing

@testable import Aletheia

@Suite("LibraryBackupCodec")
struct LibraryBackupCodecTests {

    @Test
    func roundTrip() throws {
        var chapter = LibraryBackup.SeriesEntry.ChapterEntry()
        chapter.number = 12.5
        chapter.progress = 0.4
        chapter.lastReadDate = 1_700_000_000

        var origin = LibraryBackup.SeriesEntry.OriginEntry()
        origin.sourceSlug = "moe.test.source"
        origin.seriesSlug = "slug"
        origin.chapters = [chapter]

        var series = LibraryBackup.SeriesEntry()
        series.preferredTitle = "Title"
        series.origins = [origin]
        series.collections = ["Reading"]

        var backup = LibraryBackup()
        backup.exportedByAppVersion = "1.0"
        backup.series = [series]

        let decoded = try LibraryBackupCodec.decode(LibraryBackupCodec.encode(backup))

        #expect(decoded == backup)
    }

    @Test
    func emptyRoundTrip() throws {
        let decoded = try LibraryBackupCodec.decode(LibraryBackupCodec.encode(LibraryBackup()))

        #expect(decoded == LibraryBackup())
    }

    @MainActor
    @Test
    func offMainMatchesEncode() async throws {
        var series = LibraryBackup.SeriesEntry()
        series.preferredTitle = "Title"

        var backup = LibraryBackup()
        backup.exportedByAppVersion = "1.0"
        backup.series = [series]

        let off = try await LibraryBackupCodec.encodeOffMain(backup)

        #expect(off == (try LibraryBackupCodec.encode(backup)))
    }

    @Test
    func unsupportedVersion() throws {
        let data = try LibraryBackupEnvelope.wrap(Data(), version: 0)

        #expect(throws: LibraryBackupCodec.CodecError.self) {
            try LibraryBackupCodec.decode(data)
        }
    }

    @Test
    func sourceEntryWireFormat() throws {
        var entry = LibraryBackup.SourceEntry()
        entry.ecosystem = "mihon"
        entry.externalID = 12345

        let data: Data = try entry.serializedBytes()

        #expect(data == Data([0x4A, 0x05, 0x6D, 0x69, 0x68, 0x6F, 0x6E, 0x50, 0xB9, 0x60]))
    }

    @Test
    func sourceIdentityRoundTrip() throws {
        var entry = LibraryBackup.SourceEntry()
        entry.slug = "mihon-12345"
        entry.ecosystem = "mihon"
        entry.externalID = 12345

        var backup = LibraryBackup()
        backup.sources = [entry]

        let decoded = try LibraryBackupCodec.decode(LibraryBackupCodec.encode(backup))
        let source = try #require(decoded.sources.first)

        #expect(source.hasEcosystem)
        #expect(source.ecosystem == "mihon")
        #expect(source.hasExternalID)
        #expect(source.externalID == 12345)
    }

    @Test
    func legacySourceEntryDecodes() throws {
        let payload = Data([
            0x2A, 0x13, 0x0A, 0x0C, 0x6D, 0x6F, 0x65, 0x2E, 0x74, 0x65, 0x73, 0x74, 0x2E, 0x6F,
            0x6C, 0x64,
            0x12, 0x03, 0x4F, 0x6C, 0x64,
        ])
        let data = try LibraryBackupEnvelope.wrap(payload)

        let decoded = try LibraryBackupCodec.decode(data)
        let source = try #require(decoded.sources.first)

        #expect(source.slug == "moe.test.old")
        #expect(source.name == "Old")
        #expect(source.hasEcosystem == false)
        #expect(source.hasExternalID == false)
        #expect(source.ecosystem == "")
        #expect(source.externalID == 0)
    }
}
