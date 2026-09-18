//
//  SourcePackage.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

struct SourcePackage: Sendable {
    let directory: URL
    let manifest: SourceManifest
    let filters: [SourceFilter]
    let auth: AuthManifest?
    let icon: URL?
    let script: String
    let record: Installation

    var slug: String { manifest.slug }

    struct Installation: Codable, Sendable {
        let sha256: String
        let installedDate: Date
        let listURL: URL?
        let capabilities: Set<SourceCapability>

        var builtWith: String?
    }

    enum File {
        static let manifest = "source.json"
        static let filters = "filters.json"
        static let auth = "auth.json"
        static let icon = "icon.png"
        static let script = "main.js"
        static let installation = "install.json"

        static let required = [manifest, filters, icon, script]
    }

    static func load(from directory: URL) throws -> SourcePackage {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        func data(_ name: String) throws -> Data {
            let url = directory.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: url) else {
                throw PackageError.missingFile(name)
            }
            return data
        }

        let manifest: SourceManifest
        do {
            manifest = try decoder.decode(SourceManifest.self, from: data(File.manifest))
        } catch let error as PackageError {
            throw error
        } catch {
            throw PackageError.badManifest(String(describing: error))
        }

        let filters: [SourceFilter]
        do {
            filters = try decoder.decode([SourceFilter].self, from: data(File.filters))
        } catch let error as PackageError {
            throw error
        } catch {
            throw PackageError.badManifest(String(describing: error))
        }

        let auth = try? decoder.decode(
            AuthManifest.self, from: Data(contentsOf: directory.appendingPathComponent(File.auth)))

        let script = String(decoding: try data(File.script), as: UTF8.self)

        let icon = directory.appendingPathComponent(File.icon)
        let record =
            (try? decoder.decode(
                Installation.self,
                from: Data(contentsOf: directory.appendingPathComponent(File.installation))))
            ?? Installation(
                sha256: "", installedDate: .now, listURL: nil, capabilities: [])

        return SourcePackage(
            directory: directory,
            manifest: manifest,
            filters: filters,
            auth: auth,
            icon: FileManager.default.fileExists(atPath: icon.path(percentEncoded: false))
                ? icon : nil,
            script: script,
            record: record
        )
    }

    static func installed(
        root: URL = Constants.Paths.sources, log: AppLog = .shared,
        failureLog: AppLog.Failures? = nil
    ) -> [SourcePackage] {
        let failures = failureLog ?? AppLog.Failures()
        defer {
            if failureLog == nil { failures.finish(category: .sources, log: log) }
        }
        let manager = FileManager.default
        guard
            let slugs = try? manager.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil)
        else { return [] }

        return slugs.compactMap { slug in
            guard !slug.lastPathComponent.hasPrefix(".") else { return nil }
            return versions(in: slug, log: log, failures: failures).first
        }
    }

    static func previous(
        slug: String, root: URL = Constants.Paths.sources, log: AppLog = .shared
    ) -> SourcePackage? {
        guard let slug = try? SourceManifest.validated(slug) else { return nil }
        let failures = AppLog.Failures()
        defer { failures.finish(category: .sources, log: log) }
        return versions(in: root.appendingPathComponent(slug, isDirectory: true), log: log, failures: failures)
            .dropFirst().first
    }

    private static func versions(in home: URL, log: AppLog, failures: AppLog.Failures) -> [SourcePackage] {
        let manager = FileManager.default
        guard
            let directories = try? manager.contentsOfDirectory(
                at: home, includingPropertiesForKeys: nil)
        else { return [] }

        return
            directories
            .filter {
                manager.fileExists(
                    atPath: $0.appendingPathComponent(File.script).path(percentEncoded: false))
            }
            .compactMap { directory in
                do {
                    return try load(from: directory)
                } catch {
                    failures.record(
                        "package at \(home.lastPathComponent)/\(directory.lastPathComponent) is unreadable - \(error)",
                        level: .warning, category: .sources, log: log)
                    return nil
                }
            }
            .sorted { $0.record.installedDate > $1.record.installedDate }
    }
}
