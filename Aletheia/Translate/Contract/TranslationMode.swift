//
//  TranslationMode.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/9/2026.
//

import Foundation

enum TranslationMode: Equatable {
    case off
    case painting
    case scrolling

    var isActive: Bool {
        self != .off
    }

    var toggled: TranslationMode {
        switch self {
        case .off: .off
        case .painting: .scrolling
        case .scrolling: .painting
        }
    }
}
