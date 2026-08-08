//
//  Preferences.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

enum AdultBlur: String, CaseIterable {
    case unset
    case blurred
    case shown

    func blurs(adultSource: Bool) -> Bool {
        switch self {
        case .blurred: true
        case .shown: false
        case .unset: !adultSource
        }
    }

    func toggled(adultSource: Bool) -> AdultBlur {
        blurs(adultSource: adultSource) ? .shown : .blurred
    }
}

enum Preferences {
    enum Key {
        static let gridColumns = "gridColumns"

        static let blurAdultContent = "content.blurAdult.state"

        static let includeAdultSources = "search.includeAdultSources"

        static let bypassAdultSources = "sources.bypassAdult"

        static let librarySort = "library.sort"
        static let librarySortAscending = "library.sortAscending"

        static let libraryFilter = "library.filter"
    }

    enum Default {
        static let gridColumns = 3

        static let blurAdultContent = AdultBlur.unset

        static let includeAdultSources = false

        static let bypassAdultSources = false

        static let librarySort = LibrarySort.added
        static let librarySortAscending = false
    }
}
