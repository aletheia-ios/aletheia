//
//  App.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/7/2026.
//

import Foundation

extension Constants {
    enum Backup {
        static let fileExtension = "althbackup"

        static let automaticPrefix = "aletheia-auto-"

        static let debugPrefix = "aletheia-debug-"

        static func automaticName(_ date: Date = .now, debug: Bool = false) -> String {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = .current
            formatter.dateFormat = "yyyy-MM-dd-HHmmss"

            let prefix = debug ? debugPrefix : automaticPrefix
            return "\(prefix)\(formatter.string(from: date)).\(fileExtension)"
        }

        static func isAutomatic(_ url: URL) -> Bool {
            let name = url.lastPathComponent
            return name.hasPrefix(automaticPrefix) || name.hasPrefix(debugPrefix)
        }

        static func isDebug(_ url: URL) -> Bool {
            url.lastPathComponent.hasPrefix(debugPrefix)
        }
    }

    enum Sources {
        static let fileExtension = "althsource"

        static let maxArchiveBytes = 32 * 1024 * 1024

        static let listRefresh: TimeInterval = 60 * 60
    }

    enum Tasks {
        static let refresh = "moe.aletheia.refresh"

        static let scheduledRefresh = "moe.aletheia.refresh.scheduled"

        static let scheduledBackup = "moe.aletheia.backup.scheduled"

        static let downloads = "moe.aletheia.downloads"

        static let models = "moe.aletheia.models"

        static let scheduledMetadataRefresh = "moe.aletheia.metadata.scheduled"
    }

    enum App {
        static let identifier = "group.moe.aletheia"

        static let name = "Aletheia"

        private static var shortVersion: String? {
            Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        }

        static var version: String {
            shortVersion ?? "Unknown"
        }

        static var versionLabel: String? {
            shortVersion.map { "v\($0)" }
        }
    }
}
