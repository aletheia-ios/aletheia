//
//  SourceLists.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import CryptoKit
import Foundation
import GRDB

struct SourceList: Identifiable, Hashable, Sendable {
    var record: SourceListRecord
    var index: SourceIndex?

    var id: URL { record.url }
    var name: String { index?.name ?? record.name }
    var count: Int { index?.sources.count ?? 0 }
}

actor SourceLists {
    private let database: DatabaseClient
    private let network: NetworkConfiguration
    private let installer: SourceInstaller
    private let log: AppLog

    init(
        database: DatabaseClient,
        network: NetworkConfiguration,
        installer: SourceInstaller,
        log: AppLog = .shared
    ) {
        self.database = database
        self.network = network
        self.installer = installer
        self.log = log
    }

    struct Update: Identifiable, Hashable, Sendable {
        let entry: SourceIndex.Entry
        let installedVersion: String
        let listURL: URL
        let blocked: SourceIndex.Entry.Blocked?

        var id: String { entry.slug }
    }

    enum ListError: DescribableError {
        case duplicate(URL)
        case badIndex(URL)
        case unreachable(URL, status: Int)

        var errorDescription: String? {
            switch self {
            case .duplicate: "Source List Already Added"
            case .badIndex: "Not a Source List"
            case .unreachable: "Couldn't Reach the Source List"
            }
        }

        var failureReason: String? {
            switch self {
            case .duplicate(let url):
                "\(url.host() ?? url.absoluteString) is already in your source lists."
            case .badIndex(let url):
                "\(url.host() ?? url.absoluteString) didn't return a source list."
            case .unreachable(let url, let status):
                "\(url.host() ?? url.absoluteString) responded with \(status)."
            }
        }

        var isRetryable: Bool {
            if case .unreachable = self { return true }
            return false
        }
    }
}

extension SourceLists {
    func all() async throws -> [SourceList] {
        let records = try await database.reader.read { db in
            try SourceListRecord.native
                .order(SourceListRecord.Columns.addedDate)
                .fetchAll(db)
        }
        return records.map { SourceList(record: $0, index: cached($0.url)) }
    }

    func add(url: URL) async throws -> SourceList {
        let url = Self.normalised(url)

        let existing = try await database.reader.read { db in
            try SourceListRecord.filter(SourceListRecord.Columns.url == url).fetchOne(db)
        }
        if existing != nil { throw ListError.duplicate(url) }

        let fetched = try await fetch(url, etag: nil)
        guard case .fresh(let index, let data, let etag) = fetched else {
            throw ListError.badIndex(url)
        }

        let record = try await database.writer.write { db -> SourceListRecord in
            var record = SourceListRecord(
                url: url, name: index.name, refreshedDate: .now, etag: etag)
            try record.insert(db)
            return record
        }

        write(data, for: url)
        log.log("source list added - \(url), \(index.sources.count) sources", category: .sources)
        return SourceList(record: record, index: index)
    }

    func remove(_ list: SourceList) async throws {
        try await database.writer.write { db in
            _ =
                try SourceListRecord
                .filter(SourceListRecord.Columns.url == list.record.url)
                .deleteAll(db)
        }
        try? FileManager.default.removeItem(at: cacheURL(list.record.url))
        log.log("source list removed - \(list.record.url)", category: .sources)
    }

    enum Refreshed: Sendable {
        case unchanged(SourceIndex)
        case changed(SourceIndex)

        var index: SourceIndex {
            switch self {
            case .unchanged(let index), .changed(let index): index
            }
        }

        var isChanged: Bool {
            if case .changed = self { return true }
            return false
        }
    }

    @discardableResult
    func refresh(_ list: SourceList, force: Bool = false) async throws -> Refreshed {
        if !force, let refreshed = list.record.refreshedDate,
            Date.now.timeIntervalSince(refreshed) < Constants.Sources.listRefresh,
            let cached = cached(list.record.url)
        {
            return .unchanged(cached)
        }

        let url = list.record.url
        switch try await fetch(url, etag: list.record.etag) {
        case .unchanged:
            try await touch(url, name: nil, etag: list.record.etag)
            let cached = cached(url) ?? SourceIndex(name: list.name, updatedDate: .now, sources: [])
            return .unchanged(cached)

        case .fresh(let index, let data, let etag):
            write(data, for: url)
            try await touch(url, name: index.name, etag: etag)
            return .changed(index)
        }
    }

    struct Report: Sendable, Hashable {
        var changed = 0
        var unchanged = 0
        var failed = 0
        var updates = 0
    }

    @discardableResult
    func refreshAll(force: Bool = false) async -> Report {
        var report = Report()
        let failures = AppLog.Failures()
        defer {
            failures.finish(category: .sources, log: log)
            log.log(
                "lists refreshed: \(report.changed) changed, \(report.unchanged) same, \(report.failed) failed",
                category: .sources
            )
        }
        let lists: [SourceList]
        do {
            lists = try await all()
        } catch {
            guard !Failure.isCancellation(error) else { return report }
            failures.record("source lists read failed - \(error)", category: .sources, log: log)
            report.failed += 1
            return report
        }

        for list in lists {
            do {
                switch try await refresh(list, force: force) {
                case .changed: report.changed += 1
                case .unchanged: report.unchanged += 1
                }
            } catch {
                guard !Failure.isCancellation(error) else { break }
                report.failed += 1
                failures.record(
                    "list refresh failed for \(list.record.url.host() ?? "?"): \(error)",
                    level: .warning, category: .sources, log: log)
            }
        }

        do {
            report.updates = try await updates().filter { $0.blocked == nil }.count
        } catch {
            guard !Failure.isCancellation(error) else { return report }
            failures.record("source updates read failed - \(error)", category: .sources, log: log)
            report.failed += 1
        }
        return report
    }
}

extension SourceLists {
    func updates() async throws -> [Update] {
        let installed = try await database.reader.read { db in
            try SourceRecord
                .filter(SourceRecord.Columns.installed == true)
                .fetchAll(db)
        }
        guard !installed.isEmpty else { return [] }

        let bySlug = Dictionary(
            installed.map { ($0.slug, $0) }, uniquingKeysWith: { first, _ in first })

        var found: [Update] = []
        for list in try await all() {
            guard let index = list.index else { continue }
            for entry in index.sources {
                guard let row = bySlug[entry.slug] else { continue }

                guard entry.version.compare(row.version, options: .numeric) == .orderedDescending
                else { continue }

                found.append(
                    Update(
                        entry: entry,
                        installedVersion: row.version,
                        listURL: list.record.url,
                        blocked: entry.blocked
                    ))
            }
        }
        return found
    }

    func update(_ update: Update) async throws {
        let staged = try await installer.stage(
            download: update.entry.downloadURL, expectedSHA: update.entry.sha256)
        do {
            try await installer.install(
                staged, from: update.listURL, builtWith: update.entry.builtWith)
        } catch {
            installer.discard(staged)
            throw error
        }
    }

    @discardableResult
    func updateAll() async throws -> Int {
        var updated = 0
        let failures = AppLog.Failures()
        defer {
            failures.finish(category: .sources, log: log)
            log.log("updated \(updated) source(s), \(failures.count) failed", category: .sources)
        }
        for pending in try await updates() where pending.blocked == nil {
            do {
                try await update(pending)
                updated += 1
            } catch {
                if Failure.isCancellation(error) { throw error }
                failures.record(
                    "update failed for \(pending.entry.slug): \(error)", level: .error,
                    category: .sources, log: log)
            }
        }
        return updated
    }

    #if DEBUG
        @discardableResult
        func sync(_ list: SourceList) async throws -> Int {
            let index = try await refresh(list, force: true).index
            let rows = try await database.reader.read { db in try SourceRecord.fetchAll(db) }
            let bySlug = Dictionary(
                rows.map { ($0.slug, $0) }, uniquingKeysWith: { first, _ in first })

            var changed = 0
            for entry in index.sources {
                guard let row = bySlug[entry.slug], row.installed, row.hash != entry.sha256 else {
                    continue
                }
                try await install(entry, from: list.record.url)
                changed += 1
            }
            return changed
        }
    #endif

    func install(_ entry: SourceIndex.Entry, from listURL: URL) async throws {
        let staged = try await installer.stage(
            download: entry.downloadURL, expectedSHA: entry.sha256)
        do {
            try await installer.install(staged, from: listURL, builtWith: entry.builtWith)
        } catch {
            installer.discard(staged)
            throw error
        }
    }

}

extension SourceLists {
    private enum Fetched {
        case fresh(SourceIndex, data: Data, etag: String?)
        case unchanged
    }

    private func fetch(_ url: URL, etag: String?) async throws -> Fetched {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }

        let (data, response) = try await network.send(request)
        if response.statusCode == 304 { return .unchanged }
        guard (200..<300).contains(response.statusCode) else {
            throw ListError.unreachable(url, status: response.statusCode)
        }

        do {
            let index = try SourceIndex.decode(data, from: url)
            return .fresh(index, data: data, etag: response.value(forHTTPHeaderField: "ETag"))
        } catch {
            throw ListError.badIndex(url)
        }
    }

    private func touch(_ url: URL, name: String?, etag: String?) async throws {
        try await database.writer.write { db in
            guard
                var record =
                    try SourceListRecord
                    .filter(SourceListRecord.Columns.url == url).fetchOne(db)
            else { return }

            _ = try record.updateChanges(db) {
                if let name { $0.name = name }
                $0.refreshedDate = .now
                $0.etag = etag
            }
        }
    }

    static func candidate(typed text: String) -> URL? {
        web(URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)))
    }

    static func candidate(link url: URL) -> URL? {
        guard url.scheme == Constants.Links.scheme, url.host() == Constants.Links.addListHost else {
            return nil
        }
        let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == Constants.Links.urlQuery }?.value
        return web(raw.flatMap(URL.init(string:)))
    }

    private static func web(_ url: URL?) -> URL? {
        guard let url, url.scheme == "https" || url.scheme == "http" else { return nil }
        return url
    }

    static func normalised(_ url: URL) -> URL {
        guard url.query() == nil, !url.lastPathComponent.hasSuffix(".json") else { return url }
        return url.appending(path: "index.json")
    }
}

extension SourceLists {
    private var cacheDirectory: URL {
        installer.root.appendingPathComponent(".lists", isDirectory: true)
    }

    private func cacheURL(_ url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
            .map { String(format: "%02x", $0) }.joined()
        return cacheDirectory.appendingPathComponent("\(digest.prefix(12)).json")
    }

    private func cached(_ url: URL) -> SourceIndex? {
        guard let data = try? Data(contentsOf: cacheURL(url)) else { return nil }
        return try? SourceIndex.decode(data, from: url)
    }

    private func write(_ data: Data, for url: URL) {
        try? FileManager.default.createDirectory(
            at: cacheDirectory, withIntermediateDirectories: true)
        try? data.write(to: cacheURL(url), options: .atomic)
    }
}
