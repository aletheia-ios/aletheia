//
//  Compositor+Persistence.swift
//  Aletheia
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
        private let credentials: KeychainStore
        private let tokens: KeychainStore
        private let sources: URL

        init(
            database: DatabaseClient,
            registry: Registry,
            downloads: Downloads,
            credentials: KeychainStore = Keychain.sources,
            tokens: KeychainStore = Keychain.trackers,
            sources: URL = Constants.Paths.sources
        ) {
            self.database = database
            self.registry = registry
            self.downloads = downloads
            self.credentials = credentials
            self.tokens = tokens
            self.sources = sources
        }

        func wipe() async throws {
            AppLog.shared.log("wipe starting", category: .library)

            await downloads.cancelAll()

            let deleted = try await database.writer.write { db -> Int in
                var total = 0
                for record in DatabaseClient.allRecords.reversed() {
                    total += try record.deleteAll(db)
                }
                return total
            }

            let slugs = credentials.accounts() + registry.sources.map(\.descriptor.slug)
            credentials.deleteAll()
            tokens.deleteAll()
            await SourceWebStore.clear(slugs: slugs)

            await registry.reconcile(root: sources)
            await downloads.sweep()

            AppLog.shared.log(
                "wipe complete - \(deleted) row(s) cleared, credentials cleared, sources reconciled",
                category: .library)
        }

        @discardableResult
        func applySmartCollections() async -> Set<CollectionRecord.ID> {
            let started = Date.now

            do {
                let frozen = try await database.writer.write { db in
                    try CollectionRules.reconcile(in: db)
                }

                let elapsed = Int(Date.now.timeIntervalSince(started) * 1000)
                AppLog.shared.log(
                    "smart collections applied in \(elapsed)ms, \(frozen.count) frozen",
                    category: .library)

                return frozen
            } catch {
                AppLog.shared.log(
                    "smart collections failed - \(error)", level: .error, category: .library)
                return []
            }
        }

        func browsedCount() async -> Int {
            (try? await database.reader.read { db in
                try SeriesRecord
                    .filter(SeriesRecord.Columns.inLibrary == false)
                    .fetchCount(db)
            }) ?? 0
        }

        func purge() async throws -> Int {
            let deleted = try await database.writer.write { db in
                try SeriesRecord
                    .filter(SeriesRecord.Columns.inLibrary == false)
                    .deleteAll(db)
            }
            AppLog.shared.log("purged \(deleted) series not in library", category: .library)
            return deleted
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
                    "cleaned \(deleted) unread series not in library", category: .library)
            } catch {
                AppLog.shared.log("clean failed - \(error)", level: .error, category: .library)
            }
        }
    }
}
