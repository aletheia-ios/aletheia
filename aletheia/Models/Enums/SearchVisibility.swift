//
//  SearchVisibility.swift
//  aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

enum SearchVisibility: String, Codable, Sendable, CaseIterable {
    case unset
    case hidden
    case shown

    func hides(adultSource: Bool) -> Bool {
        switch self {
        case .hidden: true
        case .shown: false
        case .unset: adultSource
        }
    }
}
