//
//  Preferences.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

enum Preferences {
    enum Key {
        static let gridColumns = "gridColumns"

        static let recentSearches = "search.recent"
        static let searchAdultSources = "search.adultSources"
        static let recentStorySearches = "search.story.recent"
        static let wrappedShownDay = "search.picks.wrappedShownDay"

        static let developerListURL = "sources.developerListURL"

        static let librarySort = "library.sort"
        static let librarySortAscending = "library.sortAscending"

        static let libraryFilter = "library.filter"

        static let homeDismissed = "home.dismissed"

        static let announcedVersion = "changelog.announcedVersion"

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

        static let downloadsMobileData = "downloads.mobileData"
        static let downloadsDeleteAfterReading = "downloads.deleteAfterReading"

        static let libraryBackupExportedDate = "backup.lastExport"

        static let backupFolder = "backup.folder"
        static let backupFolderName = "backup.folderName"

        static let autoBackupInterval = "backup.autoInterval"
        static let autoBackupKeep = "backup.autoKeep"
        static let autoBackupRanDate = "backup.autoLastRun"

        static let recommenderPackId = "recommender.packId"
        static let modelPlansInstall = "models.plansInstall"
    }

    enum Default {
        static let gridColumns = 3

        static let developerListURL = ""

        static let searchAdultSources = AdultSourceSearch.hidden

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

        static let autoBackupInterval = AutoBackupInterval.off
        static let autoBackupKeep = 5

        static let metadataSkipCompleted = false
        static let metadataSkipUnread = false
        static let metadataSkipNotStarted = false

        static let downloadsMobileData = MobileDataDownloads.allow
        static let downloadsDeleteAfterReading = DeleteAfterReading.off
    }
}
