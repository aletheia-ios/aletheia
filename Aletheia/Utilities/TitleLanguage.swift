//
//  TitleLanguage.swift
//  Aletheia
//
//  Created by Angelo Carasig on 15/10/2026.
//

import Foundation
import NaturalLanguage

enum TitleLanguage {
    struct Candidate {
        let value: String
        let language: String?
        var isPrimary = false
    }

    private enum Layout {
        static let englishFloor = 0.25
    }

    static func preferred(_ candidates: [Candidate]) -> String? {
        candidates
            .enumerated()
            .filter { !$0.element.value.isEmpty }
            .min { lhs, rhs in
                let left = rank(lhs.element.language)
                let right = rank(rhs.element.language)
                if left != right { return left < right }
                if lhs.element.isPrimary != rhs.element.isPrimary { return lhs.element.isPrimary }
                return lhs.offset < rhs.offset
            }?
            .element.value
    }

    static func rank(_ language: String?) -> Int {
        guard let language else { return 9 }
        let parts = language.lowercased().split(separator: "-").map(String.init)
        guard let base = parts.first else { return 9 }
        let romanized = parts.dropFirst().contains { $0 == "latn" || $0 == "ro" }

        if base == "en" { return 1 }
        if romanized, let index = ["ja", "ko", "zh"].firstIndex(of: base) { return 2 + index }
        if let index = ["ja", "ko", "zh"].firstIndex(of: base) { return 5 + index }
        return romanized ? 8 : 9
    }

    static func englishLikelihood(_ text: String) -> Double {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        return recognizer.languageHypotheses(withMaximum: 100)[.english] ?? 0
    }

    static func firstEnglish(_ titles: [String], over baseline: String?) -> String? {
        let floor = max(Layout.englishFloor, baseline.map(englishLikelihood) ?? 0)
        return titles.first { !$0.isEmpty && englishLikelihood($0) > floor }
    }
}
