//
//  TitleCasingTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("TitleCasing")
struct TitleCasingTests {

    @Test(arguments: [
            ("the lord of the rings", "The Lord of the Rings"),
            ("ALL CAPS TITLE", "All Caps Title"),
            ("don't stop", "Don't Stop"),
            ("don\u{2019}t stop", "Don\u{2019}t Stop"),
            ("attack: of titans", "Attack: Of Titans"),
            ("re:zero - starting life in another world", "Re:Zero - Starting Life in Another World"),
            ("spider-man", "Spider-man"),
            ("boku no hero academia", "Boku no Hero Academia"),
            ("", ""),
        ])
    func suggestion(input: String, expected: String) {
        let output = TitleCasing.suggestion(for: input)

        #expect(output == expected)
    }

    @Test(arguments: [
            "the lord of the rings",
            "Re:ZERO (kara hajimeru) vs. THE world",
            "stra\u{DF}e \u{DF}ig",
            "\u{C9}t\u{E9} \u{E0} paris",
            "\u{9032}\u{6483}\u{306E}\u{5DE8}\u{4EBA} vol.2",
            "!!! ... ---",
        ])
    func onlyRecases(input: String) {
        let output = TitleCasing.suggestion(for: input)

        #expect(output.count == input.count)
        #expect(output.caseInsensitiveCompare(input) == .orderedSame)
    }

    @Test
    func sharpS() {
        let leading = TitleCasing.suggestion(for: "\u{DF}ig")
        let inner = TitleCasing.suggestion(for: "stra\u{DF}e")

        #expect(leading == "\u{DF}ig")
        #expect(inner == "Stra\u{DF}e")
    }
}
