//
//  TranslationConfiguration.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import Foundation

enum TranslationConfiguration {
    private enum Key {
        static let brush = "translation.brush"
        static let expected = "translation.expected"
        static let engine = "translation.engine"
        static let instance = "translation.instance"
        static let sensitivity = "translation.sensitivity"
    }

    private static let defaults = UserDefaults.standard

    static var engine: TranslationEngine {
        get {
            guard let raw = defaults.string(forKey: Key.engine) else { return .apple }
            return TranslationEngine(rawValue: raw) ?? .apple
        }
        set { defaults.set(newValue.rawValue, forKey: Key.engine) }
    }

    static let target = Locale.Language(identifier: "en-US")

    static let targetName = "English (US)"

    static func name(of language: Locale.Language) -> String {
        Locale.current.localizedString(forIdentifier: language.minimalIdentifier)
            ?? language.minimalIdentifier
    }

    static let sources: Set<Locale.LanguageCode> = [.japanese, .korean, .chinese]

    static var brushLevel: Int {
        get {
            guard let stored = defaults.object(forKey: Key.brush) as? Int else {
                return Defaults.brushLevel
            }
            return min(max(stored, Defaults.minimumBrushLevel), Defaults.maximumBrushLevel)
        }
        set { defaults.set(newValue, forKey: Key.brush) }
    }

    static var brush: CGFloat {
        let span = CGFloat(Defaults.maximumBrushLevel - Defaults.minimumBrushLevel)
        let step = CGFloat(brushLevel - Defaults.minimumBrushLevel) / span

        return Defaults.narrowestBrush
            + (Defaults.widestBrush - Defaults.narrowestBrush) * step
    }

    static var sensitivityLevel: Int {
        get {
            guard let stored = defaults.object(forKey: Key.sensitivity) as? Int else {
                return Defaults.sensitivityLevel
            }
            return min(
                max(stored, Defaults.minimumSensitivityLevel), Defaults.maximumSensitivityLevel)
        }
        set { defaults.set(newValue, forKey: Key.sensitivity) }
    }

    static var confidence: Double {
        let span = Double(Defaults.maximumSensitivityLevel - Defaults.minimumSensitivityLevel)
        let step = Double(sensitivityLevel - Defaults.minimumSensitivityLevel) / span

        return Defaults.strictestConfidence
            + (Defaults.loosestConfidence - Defaults.strictestConfidence) * step
    }

    static var expected: Locale.Language? {
        get {
            guard let identifier = defaults.string(forKey: Key.expected) else { return nil }
            return Locale.Language(identifier: identifier)
        }
        set { defaults.set(newValue?.minimalIdentifier, forKey: Key.expected) }
    }

    static var instance: String {
        if let stored = defaults.string(forKey: Key.instance) { return stored }

        let created = UUID().uuidString
        defaults.set(created, forKey: Key.instance)

        return created
    }

    enum Defaults {
        static let minimumCharacters = 2

        static let brushLevel = 4
        static let minimumBrushLevel = 1
        static let maximumBrushLevel = 10

        static let narrowestBrush: CGFloat = 0.02
        static let widestBrush: CGFloat = 0.075

        static let foundBrush: CGFloat = 0.004

        static let sensitivityLevel = 5
        static let minimumSensitivityLevel = 1
        static let maximumSensitivityLevel = 10

        static let strictestConfidence = 0.75
        static let loosestConfidence = 0.20
    }
}
