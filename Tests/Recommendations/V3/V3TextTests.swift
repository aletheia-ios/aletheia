//
//  V3TextTests.swift
//  Tests
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("V3Text")
struct V3TextTests {

    @Test(arguments: [
        ("Sh\u{14D}nen", "shonen"),
        ("  Tower   of\tGod ", "tower of god"),
        ("STRASSE", "strasse"),
        ("\u{FF21}\u{FF22}", "ab"),
    ])
    func normalise(input: String, expected: String) {
        let normalised = V3Text.normalise(input)

        #expect(normalised == expected)
    }

    @Test
    func latinWords() {
        let words = V3Text.words("A Returner's 2nd Life, Vol 2 _x_")

        #expect(words == ["returner", "2nd", "life", "vol", "_x_"])
    }

    @Test
    func hanBigrams() {
        let words = V3Text.words("妖神记")

        #expect(words == ["妖神", "神记"])
    }

    @Test
    func hangulRuns() {
        let words = V3Text.words("나 혼자만 레벨업")

        #expect(words.map { $0.precomposedStringWithCanonicalMapping } == ["나", "혼자만", "레벨업"])
    }

    @Test(arguments: [
        ("", UInt64(0xCBF2_9CE4_8422_2325)),
        ("a", UInt64(0xAF63_DC4C_8601_EC8C)),
    ])
    func fnv(input: String, expected: UInt64) {
        let (high, low) = V3Text.fnv1a64(input)

        #expect(UInt32(bitPattern: high) == UInt32(expected >> 32))
        #expect(UInt32(bitPattern: low) == UInt32(expected & 0xFFFF_FFFF))
    }

    @Test
    func codePointOrder() {
        let jamo = "\u{1102}\u{1161}"
        let han = "\u{4E01}"

        let ordered = V3Text.codePointOrder([han, jamo])

        #expect(
            ordered.map { Array($0.unicodeScalars) }
                == [jamo, han].map { Array($0.unicodeScalars) })
        #expect(
            [han, jamo].sorted().map { Array($0.unicodeScalars) }
                != ordered.map { Array($0.unicodeScalars) })
    }
}
