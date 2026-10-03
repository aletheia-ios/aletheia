//
//  TranslationEngineTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("TranslationEngine")
struct TranslationEngineTests {

    @Test
    func appleHasNoStaticSources() {
        #expect(TranslationEngine.apple.sources.isEmpty)
    }

    @Test
    func deeplSources() {
        let sources = TranslationEngine.deepl.sources

        #expect(sources.map(\.languageCode) == [.japanese, .korean, .chinese, .chinese])
        #expect(sources.suffix(2).map(\.script) == [.hanSimplified, .hanTraditional])
    }

    @Test
    func googleSupersetsDeepl() {
        let google = Set(TranslationEngine.google.sources.map(\.minimalIdentifier))
        let deepl = Set(TranslationEngine.deepl.sources.map(\.minimalIdentifier))

        #expect(deepl.isSubset(of: google))
        #expect(google.count > deepl.count)
    }

    @Test
    func identity() {
        #expect(TranslationEngine.allCases.allSatisfy { TranslationEngine(rawValue: $0.id) == $0 })
    }
}
