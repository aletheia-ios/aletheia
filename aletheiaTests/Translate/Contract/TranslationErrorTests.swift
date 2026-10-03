//
//  TranslationErrorTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("TranslationError")
struct TranslationErrorTests {

    @Test(arguments: [
            (TranslationError.quotaExhausted, true), (.tooLong, true), (.notDrawable, true),
            (.outsidePanel, true), (.offline, false), (.throttled, false), (.untranslatable, false),
            (.unreadable, false), (.undetectable, false),
        ])
    func terminal(error: TranslationError, expected: Bool) {
        #expect(error.isTerminal == expected)
    }

    @Test(arguments: [
            (TranslationError.offline, true), (.throttled, true), (.untranslatable, true),
            (.quotaExhausted, false), (.tooLong, false), (.notDrawable, false),
            (.outsidePanel, false), (.unreadable, false), (.undetectable, false),
        ])
    func retryable(error: TranslationError, expected: Bool) {
        #expect(error.isRetryable == expected)
    }

    @Test
    func sharedRegionCopy() {
        let drawable = (TranslationError.notDrawable.sentence, TranslationError.notDrawable.glyph)
        let panel = (TranslationError.outsidePanel.sentence, TranslationError.outsidePanel.glyph)

        #expect(drawable == panel)
    }
}
