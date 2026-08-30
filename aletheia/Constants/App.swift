//
//  App.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/7/2026.
//

import Foundation

extension Constants {
    enum Tasks {
        static let refresh = "moe.aletheia.refresh"

        static let scheduledRefresh = "moe.aletheia.refresh.scheduled"

        static let downloads = "moe.aletheia.downloads"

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

        static var isPreview: Bool {
            Bundle.main.bundlePath.contains("/Previews/")
        }
    }
}
