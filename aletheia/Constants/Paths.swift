//
//  Paths.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/7/2026.
//

import Foundation

extension Constants {
    enum Paths {
        static var database: URL {
            directory("Database").appendingPathComponent("aletheia.db")
        }

        static let downloads: URL = directory("Downloads", backedUp: false)

        static let covers: URL = directory("Covers", backedUp: false)

        static let panels: URL = directory("Panels", backedUp: false)

        static let logs: URL = directory("Library/Logs", backedUp: false)

        static let performance: URL = directory("Library/Performance", backedUp: false)

        static let sources: URL = directory("Sources")

        static func relative(_ url: URL) -> String {
            let base = containerURL.path(percentEncoded: false)
            let full = url.path(percentEncoded: false)
            guard full.hasPrefix(base) else { return trimmed(full) }
            return trimmed(String(full.dropFirst(base.count).drop { $0 == "/" }))
        }

        static func resolve(_ relative: String?) -> URL? {
            guard let relative, !relative.isEmpty else { return nil }
            let url = containerURL.appending(path: relative)
            return FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
                ? url : nil
        }
    }

    // MARK: Private

    private static func trimmed(_ path: String) -> String {
        var path = path
        while path.hasSuffix("/") { path.removeLast() }
        return path
    }

    private static let containerURL: URL = {
        guard
            let url = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: Constants.App.identifier
            )
        else {
            fatalError("App Group '\(Constants.App.identifier)' not configured.")
        }

        return url
    }()

    private static func directory(_ name: String, backedUp: Bool = true) -> URL {
        var url = containerURL.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(
            at: url,
            withIntermediateDirectories: true
        )

        if !backedUp {
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }

        return url
    }

}
