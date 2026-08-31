//
//  TranslationConfiguration.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import Foundation

enum TranslationConfiguration {
    static let brush: CGFloat = 0.045

    static let target = Locale.Language(identifier: "en-US")

    static let targetName = "English (US)"

    static let sources: Set<Locale.LanguageCode> = [.japanese, .korean, .chinese]
}
