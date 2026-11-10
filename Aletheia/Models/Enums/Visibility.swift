//
//  Visibility.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/10/2026.
//

enum Visibility: String, Codable, Sendable, CaseIterable {
    case unset
    case shown
    case blurred
    case hidden

    func resolved(_ fallback: Visibility) -> Visibility {
        self == .unset ? fallback : self
    }

    var label: String {
        switch self {
        case .unset: "Default"
        case .shown: "Show"
        case .blurred: "Blur"
        case .hidden: "Hide"
        }
    }

    var rank: Int {
        switch self {
        case .unset, .shown: 0
        case .blurred: 1
        case .hidden: 2
        }
    }
}
