//
//  TranslationModeTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("TranslationMode")
struct TranslationModeTests {

    @Test(arguments: [
            (TranslationMode.off, TranslationMode.off), (.painting, .scrolling), (.scrolling, .painting),
        ])
    func toggled(mode: TranslationMode, expected: TranslationMode) {
        #expect(mode.toggled == expected)
    }

    @Test
    func active() {
        let states = [TranslationMode.off, .painting, .scrolling].map(\.isActive)

        #expect(states == [false, true, true])
    }
}
