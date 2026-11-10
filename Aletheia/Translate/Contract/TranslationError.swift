//
//  TranslationError.swift
//  Aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import Foundation

enum TranslationError: Error, Equatable {
    case notDrawable
    case outsidePanel
    case unreadable
    case undetectable
    case untranslatable
    case tooLong
    case offline
    case throttled
    case quotaExhausted

    var isTerminal: Bool {
        switch self {
        case .quotaExhausted, .tooLong, .notDrawable, .outsidePanel: true
        default: false
        }
    }

    var isRetryable: Bool {
        switch self {
        case .offline, .throttled, .untranslatable: true
        default: false
        }
    }

    var sentence: String {
        switch self {
        case .notDrawable, .outsidePanel: "Couldn't read that part of the page"
        case .unreadable: "Couldn't make out any text"
        case .undetectable: "Couldn't look for bubbles on this page"
        case .untranslatable: "Couldn't translate that"
        case .tooLong: "Too much text at once"
        case .offline: "No connection"
        case .throttled: "Too many requests. Try again shortly"
        case .quotaExhausted: "This month's limit is used up"
        }
    }

    var glyph: String {
        switch self {
        case .notDrawable, .outsidePanel: "square.dashed"
        case .unreadable: "text.badge.xmark"
        case .undetectable: "wand.and.sparkles.inverse"
        case .untranslatable: "exclamationmark.triangle"
        case .tooLong: "textformat.size"
        case .offline: "wifi.slash"
        case .throttled: "hourglass"
        case .quotaExhausted: "gauge.with.dots.needle.0percent"
        }
    }
}
