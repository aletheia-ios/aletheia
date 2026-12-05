//
//  SourceInstaller.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import CryptoKit
import Foundation
import GRDB

struct SourceInstaller: Sendable {
    let database: DatabaseClient
    let registry: Compositor.Registry
    let network: NetworkConfiguration
    let log: AppLog
    let root: URL
    let credentials: KeychainStore
    let secrets: KeychainStore

    init(
        database: DatabaseClient,
        registry: Compositor.Registry,
        network: NetworkConfiguration,
        log: AppLog = .shared,
        root: URL = Constants.Paths.sources,
        credentials: KeychainStore = Keychain.sources,
        secrets: KeychainStore = Keychain.sourceSettings
    ) {
        self.database = database
        self.registry = registry
        self.network = network
        self.log = log
        self.root = root
        self.credentials = credentials
        self.secrets = secrets
    }

    struct Staged: Sendable {
        let directory: URL
        let manifest: SourceManifest
        let auth: AuthManifest?
        let capabilities: Set<SourceCapability>
        let sha256: String
        let size: Int
        var installedVersion: String?

        var adopting: [String: [Candidate]] = [:]

        struct Candidate: Identifiable, Hashable, Sendable {
            let seriesId: Int64
            let title: String
            let cover: URL?
            let path: String?
            var sourceId: Int64? = nil

            var id: Int64 { seriesId }
        }
    }

    enum InstallError: DescribableError {
        case shaMismatch
        case slugConflict(slug: String, list: URL?, installed: String?, incoming: String?)
        case nothingToRevert

        var errorDescription: String? {
            switch self {
            case .shaMismatch: "Couldn't Verify Source"
            case .slugConflict: "Already Installed"
            case .nothingToRevert: "No Earlier Version"
            }
        }

        var failureReason: String? {
            switch self {
            case .shaMismatch:
                return
                    "It doesn't match what the source list published. It may have been tampered with."
            case .slugConflict(let slug, let list, let installed, let incoming):
                let origin = list?.host() ?? "somewhere else"
                let base = "A different build of \(slug) is already installed from \(origin)."

                guard let installed, let incoming, installed != incoming else { return base }
                return
                    "\(base) Yours was built with \(installed) and this one with \(incoming), which is often the whole difference."
            case .nothingToRevert:
                return "Only one version of this source is on your device."
            }
        }

        var isRetryable: Bool { false }
    }
}

extension SourceInstaller {
    func stage(archive: URL, expectedSHA: String? = nil) async throws -> Staged {
        let scoped = archive.startAccessingSecurityScopedResource()
        defer { if scoped { archive.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: archive)
        let sha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        if let expectedSHA, expectedSHA != sha { throw InstallError.shaMismatch }

        let staging =
            root
            .appendingPathComponent(".staging", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: staging, withIntermediateDirectories: true)

        do {
            try ZipArchive.extract(archive, into: staging)
        } catch {
            try? FileManager.default.removeItem(at: staging)
            throw error
        }

        for name in SourcePackage.File.required
        where !FileManager.default.fileExists(
            atPath: staging.appendingPathComponent(name).path(percentEncoded: false))
        {
            try? FileManager.default.removeItem(at: staging)
            throw PackageError.missingFile(name)
        }

        let package: SourcePackage
        do {
            package = try SourcePackage.load(from: staging)
            _ = try package.filters.load()
        } catch {
            try? FileManager.default.removeItem(at: staging)
            throw error
        }

        guard SourceContract.speaks(package.manifest.contractVersion) else {
            try? FileManager.default.removeItem(at: staging)
            throw PackageError.contractUnsupported(package.manifest.contractVersion)
        }
        guard
            Constants.App.version.compare(package.manifest.minAppVersion, options: .numeric)
                != .orderedAscending
        else {
            try? FileManager.default.removeItem(at: staging)
            throw PackageError.appTooOld(package.manifest.minAppVersion)
        }

        let capabilities = try await derived(from: package)

        let existing = try? await database.reader.read { db in
            try SourceRecord.filter(SourceRecord.Columns.slug == package.slug).fetchOne(db)
        }

        var installedVersion = (existing?.installed ?? false) ? existing?.version : nil

        #if DEBUG
            if DemoMode.listed("AletheiaDemoElsewhere").contains(package.slug) {
                installedVersion = nil
            }
        #endif

        return Staged(
            directory: staging,
            manifest: package.manifest,
            auth: package.auth,
            capabilities: capabilities,
            sha256: sha,
            size: data.count,
            installedVersion: installedVersion,
            adopting: await adopting(package.manifest)
        )
    }

    private func adopting(_ manifest: SourceManifest) async -> [String: [Staged.Candidate]] {
        let slugs = manifest.takeovers.compactMap { takeover -> String? in
            if case .refused = takeover { return nil }
            return takeover.slug
        }
        guard !slugs.isEmpty else { return [:] }

        let sql = """
            SELECT DISTINCT o.\(OriginRecord.Columns.seriesId.name) AS seriesId
              FROM \(OriginRecord.databaseTableName) o
              JOIN \(SourceRecord.databaseTableName) src
                ON src.\(SourceRecord.Columns.id.name) = o.\(OriginRecord.Columns.sourceId.name)
              JOIN \(SeriesRecord.databaseTableName) s
                ON s.\(SeriesRecord.Columns.id.name) = o.\(OriginRecord.Columns.seriesId.name)
             WHERE src.\(SourceRecord.Columns.slug.name) = ?
               AND s.\(SeriesRecord.Columns.inLibrary.name)
            """

        return
            (try? await database.reader.read { db in
                var found: [String: [Staged.Candidate]] = [:]
                for slug in slugs {
                    guard
                        try SourceRecord.filter(SourceRecord.Columns.slug == slug).fetchCount(db)
                            > 0
                    else { continue }

                    let ids = try Int64.fetchAll(db, sql: sql, arguments: [slug])
                    let entries =
                        try EntryView
                        .filter(ids.contains(EntryView.Columns.seriesId))
                        .fetchAll(db)

                    found[slug] =
                        entries
                        .map {
                            Staged.Candidate(
                                seriesId: $0.seriesId, title: $0.title, cover: $0.cover,
                                path: $0.path, sourceId: $0.sourceId)
                        }
                        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                }
                return found
            }) ?? [:]
    }

    func stage(download url: URL, expectedSHA: String? = nil) async throws -> Staged {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "GET"

        let (data, response) = try await network.send(request)
        guard (200..<300).contains(response.statusCode) else {
            throw NetworkError.badResponse(status: response.statusCode, response: response)
        }
        guard data.count <= Constants.Sources.maxArchiveBytes else {
            throw PackageError.tooLarge(data.count)
        }

        let temporary = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(Constants.Sources.fileExtension)
        try data.write(to: temporary, options: .atomic)
        defer { try? FileManager.default.removeItem(at: temporary) }

        return try await stage(archive: temporary, expectedSHA: expectedSHA)
    }

    private func derived(from package: SourcePackage) async throws -> Set<SourceCapability> {
        let descriptor = try SourceDescriptor(
            manifest: package.manifest, filters: package.filters, icon: nil, settings: [:])
        let bridge = ScriptBridge(
            slug: descriptor.slug, hosts: [], rateLimit: nil, network: network, log: log)
        let engine = ScriptEngine(
            slug: descriptor.slug, script: package.script, bridge: bridge, log: log)
        defer { Task { await engine.discard() } }

        let exports = try await engine.exports()
        for required in ["search", "details", "chapters", "content"]
        where !exports.contains(required) {
            throw ScriptError.missingExport(required)
        }

        var capabilities: Set<SourceCapability> = []
        if package.auth != nil { capabilities.insert(.authentication) }
        if exports.contains("comments") { capabilities.insert(.comments) }
        if exports.contains("replies") { capabilities.insert(.replies) }
        if exports.contains("chaptersChanged") { capabilities.insert(.revalidation) }
        if exports.contains("isChallenge") { capabilities.insert(.challengeOverride) }
        if exports.contains("pingURL") { capabilities.insert(.signedPing) }
        return capabilities
    }

    @discardableResult
    func install(
        _ staged: Staged, from listURL: URL? = nil, builtWith: String? = nil,
        confirming confirmed: Set<String> = [], migrating: Set<Int64> = []
    ) async throws -> [String] {
        let slug = staged.manifest.slug
        let manager = FileManager.default

        let existing = try? await database.reader.read { db in
            try SourceRecord.filter(SourceRecord.Columns.slug == slug).fetchOne(db)
        }
        if let existing, existing.installed, !existing.hash.isEmpty,
            existing.hash != staged.sha256, existing.listURL != listURL
        {
            throw InstallError.slugConflict(
                slug: slug, list: existing.listURL,
                installed: SourcePackage.installed(root: root, log: log)
                    .first { $0.slug == slug }?.record.builtWith,
                incoming: builtWith)
        }

        let installation = SourcePackage.Installation(
            sha256: staged.sha256,
            installedDate: .now,
            listURL: listURL,
            capabilities: staged.capabilities,
            builtWith: builtWith
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(installation).write(
            to: staged.directory.appendingPathComponent(SourcePackage.File.installation),
            options: .atomic)

        let home = root.appendingPathComponent(slug, isDirectory: true)
        let destination = home.appendingPathComponent(
            String(staged.sha256.prefix(12)), isDirectory: true)

        try manager.createDirectory(at: home, withIntermediateDirectories: true)
        if manager.fileExists(atPath: destination.path(percentEncoded: false)) {
            try manager.removeItem(at: destination)
        }
        try manager.moveItem(at: staged.directory, to: destination)
        prune(home, keeping: destination)

        let package = try SourcePackage.load(from: destination)
        let descriptor = try SourceDescriptor(
            manifest: package.manifest, filters: package.filters, icon: package.icon,
            settings: [:])
        let record = SourceRecord(package: package, descriptor: descriptor)

        let vacated = try await database.writer.write { db -> [String] in
            if var current =
                try SourceRecord
                .filter(SourceRecord.Columns.slug == slug).fetchOne(db)
            {
                _ = try current.updateChanges(db) {
                    $0.name = record.name
                    $0.hash = record.hash
                    $0.baseURL = record.baseURL
                    $0.referer = record.referer
                    $0.version = record.version
                    $0.contractVersion = record.contractVersion
                    $0.adult = record.adult
                    $0.listURL = record.listURL
                    $0.installedDate = record.installedDate
                    $0.packagePath = record.packagePath
                    $0.installed = true
                }
            } else {
                var new = record
                try new.insert(db)
            }

            return try adopt(
                package.manifest, confirmed: confirmed, migrating: migrating, in: db)
        }

        registry.reload()
        log.log("installed \(slug) \(record.version)", category: .sources)
        return vacated
    }

    private func adopt(
        _ manifest: SourceManifest, confirmed: Set<String>, migrating: Set<Int64>, in db: Database
    ) throws -> [String] {
        guard
            let inheritor =
                try SourceRecord
                .select(SourceRecord.Columns.id, as: SourceRecord.ID.self)
                .filter(SourceRecord.Columns.slug == manifest.slug)
                .fetchOne(db)
        else { return [] }

        var granted: Set<String> = []
        var vacated: [String] = []

        for takeover in manifest.takeovers {
            switch takeover {
            case .refused(let slug):
                log.log(
                    "\(manifest.slug) may not replace \(slug) - different namespace",
                    level: .debug, category: .sources)
                continue

            case .needsConfirmation(let slug) where !confirmed.contains(slug):
                log.log(
                    "\(manifest.slug) did not take over \(slug) - not confirmed",
                    level: .debug, category: .sources)
                continue

            case .needsConfirmation(let slug), .sameNamespace(let slug):
                guard
                    let previous =
                        try SourceRecord
                        .filter(SourceRecord.Columns.slug == slug).fetchOne(db),
                    let previousId = previous.id, previousId != inheritor
                else { continue }

                granted.insert(slug)

                let table = OriginRecord.databaseTableName
                let source = OriginRecord.Columns.sourceId.name
                let series = OriginRecord.Columns.seriesId.name
                let name = OriginRecord.Columns.slug.name

                let held =
                    try Int.fetchOne(
                        db,
                        sql: "SELECT COUNT(*) FROM \(table) WHERE \(source) = ?",
                        arguments: [previousId]) ?? 0

                let selected =
                    migrating.isEmpty
                    ? "NULL"
                    : migrating.map { "\($0)" }
                        .joined(separator: ",")
                let scope = """
                    (\(series) IN (\(selected))
                     OR \(series) IN (
                         SELECT \(SeriesRecord.Columns.id.name)
                           FROM \(SeriesRecord.databaseTableName)
                          WHERE NOT \(SeriesRecord.Columns.inLibrary.name)))
                    """

                try db.execute(
                    sql: """
                        UPDATE \(table) SET \(source) = ?
                         WHERE \(source) = ?
                           AND \(scope)
                           AND NOT EXISTS (
                               SELECT 1 FROM \(table) other
                                WHERE other.\(source) = ?
                                  AND other.\(series) = \(table).\(series)
                                  AND other.\(name) = \(table).\(name))
                        """,
                    arguments: [inheritor, previousId, inheritor])
                let moved = db.changesCount

                try db.execute(
                    sql: """
                        DELETE FROM \(table)
                         WHERE \(source) = ? AND \(scope)
                        """,
                    arguments: [previousId])
                let dropped = db.changesCount

                log.log(
                    "\(manifest.slug) took \(moved) origin(s) from \(slug), \(dropped) duplicate(s) dropped",
                    level: .debug, category: .sources)

                let remaining =
                    try Int.fetchOne(
                        db,
                        sql: "SELECT COUNT(*) FROM \(table) WHERE \(source) = ?",
                        arguments: [previousId]) ?? 0
                if held > 0, remaining == 0 { vacated.append(slug) }

                let existing =
                    try SourceClaimRecord
                    .filter(SourceClaimRecord.Columns.slug == slug)
                    .filter(SourceClaimRecord.Columns.claimantSlug == manifest.slug)
                    .fetchCount(db)
                if existing == 0 {
                    var claim = SourceClaimRecord(slug: slug, claimantSlug: manifest.slug)
                    try claim.insert(db)
                }
            }
        }

        _ =
            try SourceClaimRecord
            .filter(SourceClaimRecord.Columns.claimantSlug == manifest.slug)
            .filter(!granted.contains(SourceClaimRecord.Columns.slug))
            .deleteAll(db)

        return vacated
    }

    func uninstall(slug: String) async throws {
        let home =
            root
            .appendingPathComponent(try SourceManifest.validated(slug), isDirectory: true)
        try? FileManager.default.removeItem(at: home)

        try await database.writer.write { db in
            _ =
                try SourceRecord
                .filter(SourceRecord.Columns.slug == slug)
                .deleteAll(db)
        }

        credentials.delete(account: slug)
        secrets.delete(account: slug)
        await SourceWebStore.clear(slug: slug)
        registry.reload()
        log.log("uninstalled \(slug)", category: .sources)
    }

    func revert(slug: String) async throws {
        guard let previous = SourcePackage.previous(slug: slug, root: root, log: log) else {
            throw InstallError.nothingToRevert
        }

        let installation = SourcePackage.Installation(
            sha256: previous.record.sha256,
            installedDate: .now,
            listURL: previous.record.listURL,
            capabilities: previous.record.capabilities,
            builtWith: previous.record.builtWith
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(installation).write(
            to: previous.directory.appendingPathComponent(SourcePackage.File.installation),
            options: .atomic)

        let package = try SourcePackage.load(from: previous.directory)
        let descriptor = try SourceDescriptor(
            manifest: package.manifest, filters: package.filters, icon: package.icon,
            settings: [:])
        let record = SourceRecord(package: package, descriptor: descriptor)

        try await database.writer.write { db in
            guard
                var current =
                    try SourceRecord
                    .filter(SourceRecord.Columns.slug == slug).fetchOne(db)
            else { return }

            _ = try current.updateChanges(db) {
                $0.name = record.name
                $0.hash = record.hash
                $0.baseURL = record.baseURL
                $0.referer = record.referer
                $0.version = record.version
                $0.contractVersion = record.contractVersion
                $0.adult = record.adult
                $0.listURL = record.listURL
                $0.installedDate = record.installedDate
                $0.packagePath = record.packagePath
                $0.installed = true
            }
        }

        registry.reload()
        log.log("reverted \(slug) to \(record.version)", category: .sources)
    }

    func discard(_ staged: Staged) {
        try? FileManager.default.removeItem(at: staged.directory)
    }

    private func prune(_ home: URL, keeping current: URL) {
        let manager = FileManager.default
        guard
            let versions = try? manager.contentsOfDirectory(
                at: home, includingPropertiesForKeys: nil)
        else { return }

        let installed: (URL) -> Date = { url in
            (try? SourcePackage.load(from: url).record.installedDate) ?? .distantPast
        }

        let stale =
            versions
            .filter { $0 != current }
            .sorted { installed($0) > installed($1) }
            .dropFirst()

        for directory in stale {
            try? manager.removeItem(at: directory)
        }
    }
}
