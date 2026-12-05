//
//  LibraryBackupCodecTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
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
}
