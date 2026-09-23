//
//  StableHashTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("StableHash")
struct StableHashTests {

    @Test(arguments: [
            ("", UInt64(0xcbf2_9ce4_8422_2325)),
            ("a", 0xaf63_dc4c_8601_ec8c),
            ("foobar", 0x8594_4171_f739_67e8),
            ("\u{E9}", 0x0ac2_1707_b718_1e01),
        ])
    func knownValues(input: String, expected: UInt64) {
        let hash = StableHash.hash(input)

        #expect(hash == expected)
    }
}
