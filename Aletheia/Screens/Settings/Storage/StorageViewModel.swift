//
//  StorageViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/9/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class StorageViewModel {
    enum Folder: CaseIterable, Identifiable {
        case database
        case downloads
        case covers
        case panels
        case sources
        case logs

        var id: Self { self }

        var title: String {
            switch self {
            case .database: "Library"
            case .downloads: "Downloads"
            case .covers: "Covers"
            case .panels: "Saved Panels"
            case .sources: "Sources"
            case .logs: "Logs"
            }
        }

        var detail: String {
            switch self {
            case .database:
                "Your series, chapters, collections and history, backed up with your device"
            case .downloads: "Chapters saved for offline reading"
            case .covers: "Series artwork, fetched again if removed"
            case .panels: "Panels you saved from the reader"
            case .sources: "Installed source packages"
            case .logs: "Diagnostics for this install"
            }
        }

        var url: URL {
            switch self {
            case .database: Constants.Paths.database.deletingLastPathComponent()
            case .downloads: Constants.Paths.downloads
            case .covers: Constants.Paths.covers
            case .panels: Constants.Paths.panels
            case .sources: Constants.Paths.sources
            case .logs: Constants.Paths.logs
            }
        }
    }

    private(set) var sizes: [Folder: Int64]?
    private(set) var browsed = 0
    private(set) var purged: Int?
    var failure: Failure?

    @ObservationIgnored private let compositor: Compositor

    init(compositor: Compositor) {
        self.compositor = compositor
    }

    var total: Int64 {
        sizes?.values.reduce(0, +) ?? 0
    }

    var ranked: [Folder] {
        guard let sizes else { return [] }
        return Folder.allCases.enumerated()
            .sorted { a, b in
                let (sa, sb) = (sizes[a.element] ?? 0, sizes[b.element] ?? 0)
                return sa != sb ? sa > sb : a.offset < b.offset
            }
            .map(\.element)
    }

    func load() async {
        #if DEBUG
            if DemoMode.holds("storage") { return }
        #endif

        browsed = await compositor.db.browsedCount()

        #if DEBUG
            if DemoMode.holds("storage-browsed") { browsed = 3 }
        #endif

        sizes = await Task.detached(priority: .utility) {
            var result: [Folder: Int64] = [:]
            for folder in Folder.allCases {
                result[folder] = Self.size(of: folder.url)
            }
            return result
        }.value
    }

    func purge() async {
        do {
            #if DEBUG
                try DemoMode.fault("storage-purge")
            #endif

            purged = try await compositor.db.purge()
            browsed = 0
            compositor.assets.sweep()
            compositor.downloads.sweep()
        } catch {
            AppLog.shared.log("storage clear failed - \(error)", category: .assets)
            failure = Failure(presenting: error, fallback: "Couldn't Clear")
        }
    }

    nonisolated private static func size(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        guard
            let files = FileManager.default.enumerator(
                at: url, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
        else { return 0 }

        var total: Int64 = 0
        for case let file as URL in files {
            guard let values = try? file.resourceValues(forKeys: keys),
                values.isRegularFile == true
            else { continue }
            total += Int64(values.totalFileAllocatedSize ?? 0)
        }
        return total
    }
}
