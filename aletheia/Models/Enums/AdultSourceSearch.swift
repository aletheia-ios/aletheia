//
//  AdultSourceSearch.swift
//  aletheia
//
//  Created by Angelo Carasig on 29/10/2026.
//

import Foundation

enum AdultSourceSearch: String, CaseIterable, Identifiable {
    case hidden
    case blurred
    case shown

    var id: String { rawValue }

    var joinsSearch: Bool { self != .hidden }

    var blursCovers: Bool { self == .blurred }

    var label: String {
        switch self {
        case .hidden: "Hidden"
        case .blurred: "Blurred"
        case .shown: "Shown"
        }
    }

    static var stored: AdultSourceSearch {
        UserDefaults.standard.string(forKey: Preferences.Key.searchAdultSources)
            .flatMap(AdultSourceSearch.init(rawValue:)) ?? Preferences.Default.searchAdultSources
    }
}
