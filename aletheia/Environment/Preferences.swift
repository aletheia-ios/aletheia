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

        static let blurAdultSearch = "content.blurAdult.state"
        static let blurAdultLibrary = "content.blurAdult.library"
        static let blurAdultHome = "content.blurAdult.home"

        static let includeAdultSources = "search.includeAdultSources"

        static let recentSearches = "search.recent"

        static let bypassAdultSources = "sources.bypassAdult"

        static let librarySort = "library.sort"
        static let librarySortAscending = "library.sortAscending"

        static let libraryFilter = "library.filter"

        static let homeDismissed = "home.dismissed"

        static let statsMetric = "stats.metric"
        static let statsScope = "stats.scope"

        static let refreshSkipCompleted = "refresh.skipCompleted"
        static let refreshSkipUnread = "refresh.skipUnread"
        static let refreshSkipNotStarted = "refresh.skipNotStarted"
        static let refreshSkipRecentInterval = "refresh.skipRecentInterval"

        static let refreshAutomatic = "refresh.automatic"
        static let refreshedDate = "refresh.lastRun"
        static let refreshedAutomaticallyDate = "refresh.lastAutomaticRun"

        static let metadataRefreshInterval = "metadata.refreshInterval"
        static let metadataRefreshedDate = "metadata.lastRun"

        static let metadataSkipCompleted = "metadata.skipCompleted"
        static let metadataSkipUnread = "metadata.skipUnread"
        static let metadataSkipNotStarted = "metadata.skipNotStarted"

        static let downloadQueue = "downloads.queue"

        static let libraryBackupExportedDate = "backup.lastExport"

        static let recommenderPackId = "recommender.packId"
    }

    enum Default {
        static let gridColumns = 3

        static let blurAdultSearch = AdultBlur.unset
        static let blurAdultLibrary = AdultBlur.unset
        static let blurAdultHome = AdultBlur.unset

        static let includeAdultSources = false

        static let bypassAdultSources = false

        static let librarySort = LibrarySort.added
        static let librarySortAscending = false

        static let statsMetric = ReadingMetric.chapters
        static let statsScope = ReadingChart.Scope.week

        static let refreshSkipCompleted = false
        static let refreshSkipUnread = false
        static let refreshSkipNotStarted = false
        static let refreshSkipRecentInterval = SkipRecentInterval.off

        static let refreshAutomatic = false

        static let metadataRefreshInterval = MetadataRefreshInterval.off

        static let metadataSkipCompleted = false
        static let metadataSkipUnread = false
        static let metadataSkipNotStarted = false
    }
}
