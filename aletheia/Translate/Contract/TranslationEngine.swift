//
//  TranslationEngine.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import Foundation

enum TranslationEngine: String, CaseIterable, Identifiable {
    case apple
    case google
    case deepl

    var id: String { rawValue }

    var label: String {
        switch self {
        case .apple: "Apple"
        case .google: "Google"
        case .deepl: "DeepL"
        }
    }

    var detail: String {
        switch self {
        case .apple: "On device. Nothing leaves your phone."
        case .google: "Sends the text it reads to Google."
        case .deepl: "Sends the text it reads to DeepL."
        }
    }

    var icon: String? {
        switch self {
        case .apple: nil
        case .google: "GoogleTranslate"
        case .deepl: "DeepL"
        }
    }

    var symbol: String {
        switch self {
        case .apple: "apple.logo"
        case .google: "globe"
        case .deepl: "character.bubble"
        }
    }

    var sources: [Locale.Language] {
        switch self {
        case .apple: []
        case .google: Self.languages(["ja", "ko", "zh-Hans", "zh-Hant", "th", "vi", "id"])
        case .deepl: Self.languages(["ja", "ko", "zh-Hans", "zh-Hant"])
        }
    }

    private static func languages(_ identifiers: [String]) -> [Locale.Language] {
        identifiers.map { Locale.Language(identifier: $0) }
    }
}
