//
//  LibraryBackupEnvelopeTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("LibraryBackupEnvelope")
struct LibraryBackupEnvelopeTests {

    @Test
    func roundTrip() throws {
        let payload = Data((0..<4096).map { UInt8($0 % 7) })

        let (version, unwrapped) = try LibraryBackupEnvelope.unwrap(
            LibraryBackupEnvelope.wrap(payload))

        #expect(version == LibraryBackupEnvelope.currentVersion)
        #expect(unwrapped == payload)
    }

    @Test
    func emptyRoundTrip() throws {
        let wrapped = try LibraryBackupEnvelope.wrap(Data())

        #expect(wrapped.count == 10)

        let payload = try LibraryBackupEnvelope.unwrap(wrapped).payload

        #expect(payload.isEmpty)
    }

    @Test
    func truncated() {
        let data = Data("ALTH\0\u{1}\0\0\0".utf8)

        #expect(throws: LibraryBackupEnvelope.EnvelopeError.truncated) {
            try LibraryBackupEnvelope.unwrap(data)
        }
    }

    @Test
    func badMagic() throws {
        var data = try LibraryBackupEnvelope.wrap(Data("hello".utf8))
        data[0] = UInt8(ascii: "X")

        #expect(throws: LibraryBackupEnvelope.EnvelopeError.badMagic) {
            try LibraryBackupEnvelope.unwrap(data)
        }
    }

    @Test
    func newerVersion() throws {
        let data = try LibraryBackupEnvelope.wrap(Data("hello".utf8), version: 2)

        #expect(throws: LibraryBackupEnvelope.EnvelopeError.newerVersion(2)) {
            try LibraryBackupEnvelope.unwrap(data)
        }
    }

    @Test(arguments: [-1, 1])
    func corruptedSize(delta: Int) throws {
        let payload = Data(repeating: 0x41, count: 256)
        var data = try LibraryBackupEnvelope.wrap(payload)
        let size = UInt32(payload.count + delta)
        data.replaceSubrange(
            6..<10,
            with: [
                UInt8(size >> 24), UInt8((size >> 16) & 0xFF), UInt8((size >> 8) & 0xFF),
                UInt8(size & 0xFF),
            ])

        #expect(throws: LibraryBackupEnvelope.EnvelopeError.compressionFailed) {
            try LibraryBackupEnvelope.unwrap(data)
        }
    }
}
