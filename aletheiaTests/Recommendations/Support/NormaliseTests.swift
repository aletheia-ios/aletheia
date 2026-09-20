//
//  NormaliseTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("Normalise")
struct NormaliseTests {

    @Test(arguments: [
            ("Stra\u{DF}e", "strasse"),
            ("\u{130}stanbul", "istanbul"),
            ("\u{1F49}\u{394}\u{39F}\u{3A3}", "\u{3BF}\u{3B4}\u{3BF}\u{3C3}"),
            ("Sh\u{14D}nen", "shonen"),
            ("\u{FF26}\u{FF35}\u{FF2C}\u{FF2C}\u{FF37}\u{FF29}\u{FF24}\u{FF34}\u{FF28}", "fullwidth"),
            ("\u{1C5} digraph", "dz digraph"),
            ("\u{2460}\u{2461}\u{2462}", "123"),
        ])
    func fixtures(input: String, expected: String) {
        let key = Normalise.key(input)

        #expect(key == expected)
    }

    @Test(arguments: [
            ("  Hello,  World!! ", "hello world"),
            ("Re:Zero - Starting Life", "re zero starting life"),
            ("snake_case_title", "snake_case_title"),
            ("!!!", ""),
            ("", ""),
        ])
    func separators(input: String, expected: String) {
        let key = Normalise.key(input)

        #expect(key == expected)
    }

    @Test
    func cjk() {
        let title = "\u{9032}\u{6483}\u{306E}\u{5DE8}\u{4EBA}"

        let key = Normalise.key(title)

        #expect(key == title)
    }
}
