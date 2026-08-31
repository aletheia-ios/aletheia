//
//  TranslationError.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import Foundation

enum TranslationError: Error, Equatable {
    case notDrawable
    case outsidePanel
    case unreadable
    case untranslatable

    var sentence: String {
        switch self {
        case .notDrawable, .outsidePanel: "Couldn't read that part of the page"
        case .unreadable: "Couldn't make out any text"
        case .untranslatable: "Couldn't translate that"
        }
    }
}
