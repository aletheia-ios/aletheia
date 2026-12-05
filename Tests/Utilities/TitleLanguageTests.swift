//
//  TitleLanguageTests.swift
//  Tests
//
//  Created by Angelo Carasig on 15/10/2026.
//

import Testing

@testable import Aletheia

@Suite("TitleLanguage")
struct TitleLanguageTests {
    @Test
    func order() {
        let tags: [String?] = [
            "en", "ja-Latn", "ko-ro", "zh-Latn", "ja", "ko", "zh-Hant", "th-Latn", nil,
        ]

        let ranks = tags.map(TitleLanguage.rank)

        #expect(ranks == ranks.sorted())
        #expect(Set(ranks).count == ranks.count)
    }

    @Test
    func preferred() {
        let native = TitleLanguage.Candidate(value: "회귀자와 맹인 성녀", language: "ko", isPrimary: true)
        let romanized = TitleLanguage.Candidate(
            value: "Hoegwijawa Maengin Seongnyeo", language: "ko-Latn")
        let english = TitleLanguage.Candidate(
            value: "The Regressor and the Blind Saint", language: "en")

        #expect(TitleLanguage.preferred([native, romanized, english]) == english.value)
        #expect(TitleLanguage.preferred([native, romanized]) == romanized.value)
        #expect(TitleLanguage.preferred([native]) == native.value)
        #expect(TitleLanguage.preferred([]) == nil)
    }

    @Test
    func tiebreak() {
        let first = TitleLanguage.Candidate(value: "Regressor and Blind Saint", language: "en")
        let primary = TitleLanguage.Candidate(
            value: "The Regressor and the Blind Saint", language: "en", isPrimary: true)
        let empty = TitleLanguage.Candidate(value: "", language: "en", isPrimary: true)

        #expect(TitleLanguage.preferred([first, primary]) == primary.value)
        #expect(TitleLanguage.preferred([empty, first]) == first.value)
    }

    @Test
    func firstEnglish() {
        let synonyms = [
            "Kimetsu", "The Regressor and the Blind Saintess",
            "The Regressionist and the Blind Saintess",
        ]

        let picked = TitleLanguage.firstEnglish(synonyms, over: "Hoegwijawa Maengin Seongnyeo")

        #expect(picked == "The Regressor and the Blind Saintess")
    }

    @Test
    func noEnglish() {
        #expect(
            TitleLanguage.firstEnglish(["Kimetsu no Yaiba", "Tian Guan Ci Fu"], over: nil) == nil)
        #expect(TitleLanguage.firstEnglish([], over: "Hoegwijawa Maengin Seongnyeo") == nil)
    }

    @Test
    func baselineStands() {
        #expect(TitleLanguage.firstEnglish(["Solo Leveling"], over: "One Piece") == nil)
    }
}
