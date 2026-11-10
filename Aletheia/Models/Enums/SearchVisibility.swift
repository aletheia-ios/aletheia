//
//  SearchVisibility.swift
//  Aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

enum SearchVisibility: String, Codable, Sendable, CaseIterable {
    case unset
    case hidden
    case shown

    func hides(adultSource: Bool, includingAdultSources: Bool = false) -> Bool {
        switch self {
        case .hidden: true
        case .shown: false
        case .unset: adultSource && !includingAdultSources
        }
    }
}
