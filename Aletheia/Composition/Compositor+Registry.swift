//
//  Compositor+Registry.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Foundation
import GRDB
import Synchronization
import Tagged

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
        private let slugsByID = Mutex<[Int64: String]>([:])
        private let database: DatabaseClient
        private let loader: @Sendable ([SourcePackage]?) -> [Source]
        private let launched: Mutex<[SourcePackage]?>

        convenience init(sources: [Source], database: DatabaseClient) {
            self.init(loading: { _ in sources }, database: database)
        }

        init(
            loading loader: @escaping @Sendable ([SourcePackage]?) -> [Source],
            packages: [SourcePackage]? = nil,
            database: DatabaseClient
        ) {
            self.state = Mutex(Snapshot(loader(packages)))
            self.database = database
            self.loader = loader
            self.launched = Mutex(packages)
        }

        var sources: [Source] {
            state.withLock { $0.sources }
        }

        func source(slug: String) -> Source? {
            state.withLock { $0.bySlug[slug] }
        }

        func source(declaring host: String) -> Source? {
            state.withLock { snapshot in
                let matches = snapshot.sources.filter {
                    SourceDescriptor.declares(host, in: $0.descriptor.hosts)
                }

                return matches.count == 1 ? matches.first : nil
            }
        }

        func slug(forSourceID id: Int64) -> String? {
            slugsByID.withLock { $0[id] }
        }

        func replace(_ sources: [Source]) {
            let snapshot = Snapshot(sources)
            state.withLock { $0 = snapshot }

            let records = (try? database.reader.read { try SourceRecord.fetchAll($0) }) ?? []
            let slugs = records.reduce(into: [Int64: String]()) { out, record in
                if let id = record.id { out[id.rawValue] = record.slug }
            }
            slugsByID.withLock { $0 = slugs }
        }

        func reload() {
            replace(loader(nil))
        }

        @concurrent
        func reconcile(root: URL = Constants.Paths.sources) async {
            let standard = root == Constants.Paths.sources
            let packages =
                (standard ? launched.withLock { $0.take() } : nil)
                ?? SourcePackage.installed(root: root)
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
                    try SourceRecord.reconcile(
                        with: records, scope: { $0.ecosystem == SourceEcosystemID.aletheia },
                        in: db)
                }
                AppLog.shared.log(
                    "reconciled \(records.count) installed source(s)", category: .sources)
            } catch {
                AppLog.shared.log(
                    "source reconcile failed - \(error)", level: .error, category: .sources)
            }

            replace(loader(standard ? packages : nil))
        }
    }
}
