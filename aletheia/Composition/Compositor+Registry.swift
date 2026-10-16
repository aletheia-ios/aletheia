//
//  Compositor+Registry.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Foundation
import GRDB
import Synchronization

extension Compositor {
    final class Registry: Sendable {
        struct Snapshot: Sendable {
            let sources: [Source]
            let bySlug: [String: Source]

            init(_ sources: [Source]) {
                var seen: Set<String> = []
                let unique = sources.filter { source in
                    let slug = source.descriptor.slug
                    guard seen.insert(slug).inserted else {
                        AppLog.shared.log(
                            "duplicate source slug '\(slug)' ignored", level: .warning,
                            category: .sources)
                        return false
                    }
                    return true
                }

                self.sources = unique.sorted { lhs, rhs in
                    let left = lhs.descriptor.adultOnly
                    let right = rhs.descriptor.adultOnly

                    guard left == right else { return !left }
                    return lhs.descriptor.name.localizedStandardCompare(rhs.descriptor.name)
                        == .orderedAscending
                }
                self.bySlug = Dictionary(
                    unique.map { ($0.descriptor.slug, $0) }, uniquingKeysWith: { first, _ in first }
                )
            }
        }

        private let state: Mutex<Snapshot>
        private let database: DatabaseClient
        private let loader: @Sendable () -> [Source]

        convenience init(sources: [Source], database: DatabaseClient) {
            self.init(loading: { sources }, database: database)
        }

        init(loading loader: @escaping @Sendable () -> [Source], database: DatabaseClient) {
            self.state = Mutex(Snapshot(loader()))
            self.database = database
            self.loader = loader
        }

        var sources: [Source] {
            state.withLock { $0.sources }
        }

        func source(slug: String) -> Source? {
            state.withLock { $0.bySlug[slug] }
        }

        func replace(_ sources: [Source]) {
            let snapshot = Snapshot(sources)
            state.withLock { $0 = snapshot }
        }

        func reload() {
            replace(loader())
        }

        @concurrent
        func reconcile(root: URL = Constants.Paths.sources) async {
            let packages = SourcePackage.installed(root: root)
            let records = packages.compactMap { package -> SourceRecord? in
                guard
                    let descriptor = try? SourceDescriptor(
                        manifest: package.manifest,
                        filters: package.filters,
                        icon: package.icon,
                        settings: [:]
                    )
                else { return nil }
                return SourceRecord(package: package, descriptor: descriptor)
            }

            do {
                try await database.writer.write { db in
                    try SourceRecord.reconcile(with: records, in: db)
                }
                AppLog.shared.log(
                    "reconciled \(records.count) installed source(s)", category: .sources)
            } catch {
                AppLog.shared.log(
                    "source reconcile failed - \(error)", level: .error, category: .sources)
            }

            reload()
        }
    }
}
