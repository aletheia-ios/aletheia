//
//  TranslationAvailability.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import Foundation
import Translation

enum TranslationAvailability {
    struct Language: Identifiable, Equatable {
        let language: Locale.Language
        let installed: Bool

        var id: String { language.minimalIdentifier }

        var name: String {
            Locale.current.localizedString(forIdentifier: language.minimalIdentifier)
                ?? language.minimalIdentifier
        }
    }

    static func sources() async -> [Language] {
        let availability = LanguageAvailability()
        let supported = await availability.supportedLanguages
            .filter { language in
                guard let code = language.languageCode else { return false }
                return TranslationConfiguration.sources.contains(code)
            }

        let statuses = await withTaskGroup(of: (String, LanguageAvailability.Status).self) {
            group in
            for language in supported {
                group.addTask {
                    let status = await availability.status(
                        from: language, to: TranslationConfiguration.target)
                    return (language.minimalIdentifier, status)
                }
            }

            var collected: [String: LanguageAvailability.Status] = [:]
            for await pair in group {
                collected[pair.0] = pair.1
            }
            return collected
        }

        return
            supported
            .map { Language(language: $0, installed: statuses[$0.minimalIdentifier] == .installed) }
            .sorted { $0.name < $1.name }
    }
}
