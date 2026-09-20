//
//  NumpyHeaderTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("NumpyHeader")
struct NumpyHeaderTests {

    private static let magic: [UInt8] = [0x93, 0x4E, 0x55, 0x4D, 0x50, 0x59]

    private func file(_ header: String, major: UInt8 = 1, declaredLength: Int? = nil) -> Data {
        let body = Array(header.utf8)
        let length = declaredLength ?? body.count
        var bytes = Self.magic + [major, 0]
        bytes += [UInt8(length & 0xFF), UInt8((length >> 8) & 0xFF)]
        if major >= 2 {
            bytes += [UInt8((length >> 16) & 0xFF), UInt8((length >> 24) & 0xFF)]
        }
        return Data(bytes + body)
    }

    @Test
    func version1() throws {
        let header = "{'descr': '<f4', 'fortran_order': False, 'shape': (3, 4), }\n"

        let parsed = try NumpyHeader.parse(file(header))

        #expect(parsed.dtype == "f4")
        #expect(parsed.shape == [3, 4])
        #expect(parsed.dataOffset == 10 + header.utf8.count)
    }

    @Test
    func version2() throws {
        let header = "{'descr': '|u1', 'fortran_order': False, 'shape': (7,), }\n"

        let parsed = try NumpyHeader.parse(file(header, major: 2))

        #expect(parsed.dtype == "u1")
        #expect(parsed.shape == [7])
        #expect(parsed.dataOffset == 12 + header.utf8.count)
    }

    @Test
    func scalar() throws {
        let data = file("{'descr': 'i8', 'fortran_order': False, 'shape': (), }")

        let parsed = try NumpyHeader.parse(data)

        #expect(parsed.dtype == "i8")
        #expect(parsed.shape.isEmpty)
    }

    @Test
    func slice() throws {
        let header = "{'descr': '<f4', 'fortran_order': False, 'shape': (2,), }"
        let padded = Data([0, 0, 0]) + file(header)

        let parsed = try NumpyHeader.parse(padded.dropFirst(3))

        #expect(parsed.dataOffset == 10 + header.utf8.count)
    }

    @Test(arguments: [
            "{'descr': '<f4', 'fortran_order': True, 'shape': (3,), }",
            "{'fortran_order': False, 'shape': (3,), }",
            "{'descr': '<f4', 'shape': (3,), }",
            "{'descr': '<f4', 'fortran_order': False, }",
            "{'descr': '<f4', 'fortran_order': False, 'shape': (3, x), }",
        ])
    func malformed(header: String) {
        let data = file(header)

        #expect(throws: NumpyHeaderError.self) { try NumpyHeader.parse(data) }
    }

    @Test
    func truncated() {
        let data = file("{'descr': '<f4'}", declaredLength: 500)

        #expect(throws: NumpyHeaderError.self) { try NumpyHeader.parse(data) }
    }

    @Test(arguments: [
            Data([0x93, 0x4E]),
            Data([0x93, 0x4E, 0x55, 0x4D, 0x50, 0x59, 2, 0, 0, 0]),
            Data([0x93, 0x4E, 0x55, 0x4D, 0x50, 0x59, 3, 0, 0, 0, 0]),
            Data(repeating: 0, count: 32),
            Data([0x93, 0x4E, 0x55, 0x4D, 0x50, 0x59, 4, 0, 0, 0, 0, 0]),
        ])
    func prologue(data: Data) {
        #expect(throws: NumpyHeaderError.self) { try NumpyHeader.parse(data) }
    }
}
