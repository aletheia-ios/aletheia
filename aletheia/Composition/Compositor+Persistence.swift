//
//  Compositor+Persistence.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Foundation
import GRDB

extension Compositor {
    struct Persistence: Sendable {
        private let database: DatabaseClient
        private let registry: Registry
        private let downloads: Downloads

        init(database: DatabaseClient, registry: Registry, downloads: Downloads) {
            self.database = database
            self.registry = registry
            self.downloads = downloads
        }

        func wipe() async throws {
            AppLog.shared.log("wipe starting", category: "wipe")

            await downloads.cancelAll()

            let deleted = try await database.writer.write { db -> Int in
                var total = 0
                for record in DatabaseClient.allRecords.reversed() {
                    total += try record.deleteAll(db)
                }
                return total
            }

            Keychain.sources.deleteAll()
            Keychain.trackers.deleteAll()

            await registry.seed()
            await downloads.sweep()

            AppLog.shared.log(
                "wipe complete - \(deleted) row(s) cleared, credentials cleared, sources reseeded",
                category: "wipe")
        }

        func applySmartCollections() async {
            let started = Date.now

            do {
                try await database.writer.write { db in
                    try CollectionRules.reconcile(in: db)
                }

                let elapsed = Int(Date.now.timeIntervalSince(started) * 1000)
                AppLog.shared.log("smart collections applied in \(elapsed)ms", category: "rules")
            } catch {
                AppLog.shared.log(
                    "smart collections FAILED - \(error)", level: .error, category: "rules")
            }
        }

        func clean() async {
            do {
                let deleted = try await database.writer.write { db in
                    let never = Date.distantPast
                    return
                        try SeriesRecord
                        .filter(SeriesRecord.Columns.lastReadDate == never)
                        .filter(SeriesRecord.Columns.inLibrary == false)
                        .filter(SeriesRecord.Columns.status == Status.planning.rawValue)
                        .deleteAll(db)
                }
                AppLog.shared.log(
                    "cleaned \(deleted) unread series not in library", category: "clean")
            } catch {
                AppLog.shared.log("clean FAILED - \(error)", level: .error, category: "clean")
            }
        }
    }
}
