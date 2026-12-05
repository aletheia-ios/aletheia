//
//  SourceInstallerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import CryptoKit
import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("SourceInstaller")
struct SourceInstallerTests {

    private struct Harness {
        let client: DatabaseClient
        let root: URL
        let network: StubNetwork
        let credentials: KeychainStore
        let secrets: KeychainStore
        let installer: SourceInstaller

        init() throws {
            client = try DatabaseClient(inMemory: ())
            root = try SourceArchive.scratch()
            network = StubNetwork()
            credentials = KeychainStore(service: "moe.aletheia.tests.\(UUID())")
            secrets = KeychainStore(service: "moe.aletheia.tests.\(UUID())")
            installer = SourceInstaller(
                database: client, registry: Seed.registry(client), network: network, root: root,
                credentials: credentials, secrets: secrets)
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: root)
            credentials.deleteAll()
            secrets.deleteAll()
        }

        func archive(
            _ slug: String = "moe.test.source", version: String = "1.0.0",
            contractVersion: String = "1.0", replaces: [String] = [],
            script: String = SourceArchive.script, filters: String = "[]", omitting: String? = nil
        ) throws -> URL {
            try SourceArchive.build(
                slug: slug, version: version, contractVersion: contractVersion,
                replaces: replaces, script: script, filters: filters, omitting: omitting, in: root)
        }

        @discardableResult
        func install(
            _ slug: String = "moe.test.source", version: String = "1.0.0",
            replaces: [String] = [], from list: URL? = nil, migrating: Set<Int64> = []
        ) async throws -> (SourceInstaller.Staged, [String]) {
            let staged = try await installer.stage(
                archive: archive(slug, version: version, replaces: replaces))
            let vacated = try await installer.install(staged, from: list, migrating: migrating)
            return (staged, vacated)
        }

        func builds(_ slug: String) throws -> [String] {
            try FileManager.default
                .contentsOfDirectory(
                    atPath: root.appendingPathComponent(slug).path(percentEncoded: false)
                )
                .sorted()
        }

        func staging() -> [String] {
            let path = root.appendingPathComponent(".staging").path(percentEncoded: false)
            return (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
        }

        func age(_ slug: String) throws {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            for build in try builds(slug) {
                let file = root.appendingPathComponent(slug).appendingPathComponent(build)
                    .appendingPathComponent(SourcePackage.File.installation)
                let record = try decoder.decode(
                    SourcePackage.Installation.self, from: Data(contentsOf: file))
                let aged = SourcePackage.Installation(
                    sha256: record.sha256, installedDate: record.installedDate - 60,
                    listURL: record.listURL, capabilities: record.capabilities,
                    builtWith: record.builtWith)
                try encoder.encode(aged).write(to: file)
            }
        }

        func source(_ slug: String) throws -> SourceRecord? {
            try client.reader.read { db in
                try SourceRecord.filter(SourceRecord.Columns.slug == slug).fetchOne(db)
            }
        }

        func sourceId(of origin: OriginRecord) throws -> Int64? {
            try client.reader.read { db in
                try OriginRecord.fetchOne(db, key: origin.id!.rawValue)?.sourceId?.rawValue
            }
        }

        func exists(_ origin: OriginRecord) throws -> Bool {
            try client.reader.read { db in
                try OriginRecord.fetchOne(db, key: origin.id!.rawValue) != nil
            }
        }

        func claims() throws -> [String] {
            try client.reader.read { db in
                try SourceClaimRecord.fetchAll(db).map { "\($0.slug)>\($0.claimantSlug)" }
            }
        }
    }

    private func sha(_ url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    }

    @Test
    func shaMismatch() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let archive = try harness.archive()

        let error = await #expect(throws: SourceInstaller.InstallError.self) {
            _ = try await harness.installer.stage(archive: archive, expectedSHA: "0000")
        }

        guard case .shaMismatch? = error else {
            Issue.record("expected shaMismatch: \(error)")
            return
        }
        #expect(harness.staging().isEmpty)
    }

    @Test
    func missingFile() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let archive = try harness.archive(omitting: SourcePackage.File.script)

        let error = await #expect(throws: PackageError.self) {
            _ = try await harness.installer.stage(archive: archive)
        }

        guard case .missingFile(let name)? = error else {
            Issue.record("expected missingFile: \(error)")
            return
        }
        #expect(name == SourcePackage.File.script)
        #expect(harness.staging().isEmpty)
    }

    @Test
    func badFilters() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let archive = try harness.archive(filters: #"[{"kind": "select"}]"#)

        let error = await #expect(throws: PackageError.self) {
            _ = try await harness.installer.stage(archive: archive)
        }

        guard case .badManifest? = error else {
            Issue.record("expected badManifest: \(error)")
            return
        }
        #expect(harness.staging().isEmpty)
    }

    @Test
    func contractTooNew() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let archive = try harness.archive(contractVersion: "2.0")

        let error = await #expect(throws: PackageError.self) {
            _ = try await harness.installer.stage(archive: archive)
        }

        guard case .contractUnsupported(let version)? = error else {
            Issue.record("expected contractUnsupported: \(error)")
            return
        }
        #expect(version == ContractVersion(major: 2, minor: 0))
        #expect(harness.staging().isEmpty)
    }

    @Test
    func missingExport() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let archive = try harness.archive(
            script: "globalThis.__source = { search() {}, details() {}, chapters() {} };")

        let error = await #expect(throws: ScriptError.self) {
            _ = try await harness.installer.stage(archive: archive)
        }

        guard case .missingExport(let name)? = error else {
            Issue.record("expected missingExport: \(error)")
            return
        }
        #expect(name == "content")
    }

    @Test
    func stages() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let archive = try harness.archive(
            script:
                "globalThis.__source = { search() {}, details() {}, chapters() {}, content() {}, comments() {} };"
        )
        let expected = try sha(archive)

        let staged = try await harness.installer.stage(archive: archive, expectedSHA: expected)

        #expect(staged.manifest.slug == "moe.test.source")
        #expect(staged.capabilities == [.comments])
        #expect(staged.sha256 == expected)
        #expect(staged.installedVersion == nil)
        #expect(
            staged.directory.deletingLastPathComponent().standardizedFileURL
                == harness.root.appendingPathComponent(".staging").standardizedFileURL)
        #expect(
            FileManager.default.fileExists(
                atPath: staged.directory.appendingPathComponent(SourcePackage.File.manifest)
                    .path(percentEncoded: false)))
    }

    @Test
    func discard() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let staged = try await harness.installer.stage(archive: harness.archive())

        harness.installer.discard(staged)

        #expect(
            !FileManager.default.fileExists(atPath: staged.directory.path(percentEncoded: false)))
    }

    @Test
    func downloadFails() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let url = URL(string: "https://list.example.test/a.althsource")!
        harness.network.serve(url, .init(status: 404))

        let error = await #expect(throws: NetworkError.self) {
            _ = try await harness.installer.stage(download: url)
        }

        guard case .badResponse(let status, _)? = error else {
            Issue.record("expected badResponse: \(error)")
            return
        }
        #expect(status == 404)
    }

    @Test
    func downloadTooLarge() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let url = URL(string: "https://list.example.test/a.althsource")!
        harness.network.serve(url, .init(body: Data(count: Constants.Sources.maxArchiveBytes + 1)))

        let error = await #expect(throws: PackageError.self) {
            _ = try await harness.installer.stage(download: url)
        }

        guard case .tooLarge(let bytes)? = error else {
            Issue.record("expected tooLarge: \(error)")
            return
        }
        #expect(bytes == Constants.Sources.maxArchiveBytes + 1)
    }

    @Test
    func downloadStages() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let archive = try harness.archive()
        let url = URL(string: "https://list.example.test/a.althsource")!
        harness.network.serve(url, .init(body: try Data(contentsOf: archive)))

        let staged = try await harness.installer.stage(download: url, expectedSHA: sha(archive))

        #expect(staged.manifest.slug == "moe.test.source")
        #expect(staged.sha256 == (try sha(archive)))
    }

    @Test
    func install() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let list = URL(string: "https://list.example.test/index.json")!

        let (staged, vacated) = try await harness.install(version: "1.2.0", from: list)

        let row = try #require(try harness.source("moe.test.source"))
        #expect(row.installed)
        #expect(row.version == "1.2.0")
        #expect(row.hash == staged.sha256)
        #expect(row.listURL == list)
        #expect(vacated.isEmpty)

        let build = harness.root.appendingPathComponent("moe.test.source")
            .appendingPathComponent(String(staged.sha256.prefix(12)))
        #expect(try harness.builds("moe.test.source") == [String(staged.sha256.prefix(12))])
        #expect(
            FileManager.default.fileExists(
                atPath: build.appendingPathComponent(SourcePackage.File.installation)
                    .path(percentEncoded: false)))
        #expect(
            !FileManager.default.fileExists(atPath: staged.directory.path(percentEncoded: false)))
    }

    @Test
    func prunes() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let (first, _) = try await harness.install(version: "1.0.0")
        try harness.age("moe.test.source")
        let (second, _) = try await harness.install(version: "2.0.0")
        try harness.age("moe.test.source")

        let (third, _) = try await harness.install(version: "3.0.0")

        let builds = try harness.builds("moe.test.source")
        #expect(builds == [second, third].map { String($0.sha256.prefix(12)) }.sorted())
        #expect(!builds.contains(String(first.sha256.prefix(12))))
        #expect(try harness.source("moe.test.source")?.version == "3.0.0")
    }

    @Test
    func slugConflict() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let first = URL(string: "https://one.example.test/index.json")!
        let second = URL(string: "https://two.example.test/index.json")!
        try await harness.install(version: "1.0.0", from: first)
        let staged = try await harness.installer.stage(archive: harness.archive(version: "2.0.0"))

        let error = await #expect(throws: SourceInstaller.InstallError.self) {
            try await harness.installer.install(staged, from: second)
        }

        guard case .slugConflict(let slug, let list, _, _)? = error else {
            Issue.record("expected slugConflict: \(error)")
            return
        }
        #expect(slug == "moe.test.source")
        #expect(list == first)
        #expect(try harness.source("moe.test.source")?.version == "1.0.0")
    }

    @Test
    func takeover() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let seeded = try await harness.client.writer.write { db in
            let old = try Seed.source("moe.test.old", in: db)
            let new = try Seed.source("moe.test.new", in: db)
            let a = try Seed.series(in: db)
            let b = try Seed.series(in: db)
            let c = try Seed.series(inLibrary: false, in: db)
            let d = try Seed.series(in: db)
            let e = try Seed.series(in: db)
            return (
                new: new,
                ids: Set([a, d, e].map { $0.id!.rawValue }),
                selected: try Seed.origin("a", series: a, source: old, in: db),
                unselected: try Seed.origin("b", series: b, source: old, in: db),
                outside: try Seed.origin("c", series: c, source: old, in: db),
                duplicate: try Seed.origin("d", series: d, source: old, in: db),
                kept: try Seed.origin("d", series: d, source: new, in: db),
                another: try Seed.origin("e", series: e, source: old, in: db)
            )
        }

        let (_, vacated) = try await harness.install(
            "moe.test.new", replaces: ["moe.test.old"], migrating: seeded.ids)

        let new = seeded.new.id!.rawValue
        let old = try #require(try harness.source("moe.test.old")?.id?.rawValue)
        #expect(try harness.sourceId(of: seeded.selected) == new)
        #expect(try harness.sourceId(of: seeded.another) == new)
        #expect(try harness.sourceId(of: seeded.outside) == new)
        #expect(try harness.sourceId(of: seeded.unselected) == old)

        #expect(try !harness.exists(seeded.duplicate))
        #expect(try harness.sourceId(of: seeded.kept) == new)

        #expect(vacated.isEmpty)
        #expect(try harness.claims() == ["moe.test.old>moe.test.new"])
    }

    @Test
    func takeoverVacates() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let ids = try await harness.client.writer.write { db in
            let old = try Seed.source("moe.test.old", in: db)
            let a = try Seed.series(in: db)
            let b = try Seed.series(in: db)
            try Seed.origin("a", series: a, source: old, in: db)
            try Seed.origin("b", series: b, source: old, in: db)
            return Set([a, b].map { $0.id!.rawValue })
        }

        let (_, vacated) = try await harness.install(
            "moe.test.new", replaces: ["moe.test.old"], migrating: ids)

        #expect(vacated == ["moe.test.old"])
    }

    @Test
    func claimWithdrawn() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        try await harness.client.writer.write { db in _ = try Seed.source("moe.test.old", in: db) }
        try await harness.install("moe.test.new", version: "1.0.0", replaces: ["moe.test.old"])

        try await harness.install("moe.test.new", version: "2.0.0")

        #expect(try harness.claims().isEmpty)
    }

    @Test
    func uninstall() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let slug = "moe.test.source"
        try await harness.install(slug)
        let origin = try await harness.client.writer.write { db in
            let source = try #require(
                try SourceRecord.filter(SourceRecord.Columns.slug == slug).fetchOne(db))
            try Seed.source("moe.test.other", in: db)
            var claim = SourceClaimRecord(slug: "moe.test.other", claimantSlug: slug)
            try claim.insert(db)
            var setting = SourceSettingRecord(sourceSlug: slug, settingId: "lang", value: "en")
            try setting.insert(db)
            return try Seed.origin(series: try Seed.series(in: db), source: source, in: db)
        }
        try harness.credentials.save("token", account: slug)
        try harness.secrets.save(["key": "value"], account: slug)

        try await harness.installer.uninstall(slug: slug)

        #expect(
            !FileManager.default.fileExists(
                atPath: harness.root.appendingPathComponent(slug).path(percentEncoded: false)))
        #expect(try harness.source(slug) == nil)

        let (settings, claims) = try await harness.client.reader.read { db in
            (try SourceSettingRecord.fetchCount(db), try SourceClaimRecord.fetchCount(db))
        }
        #expect(settings == 0)
        #expect(claims == 0)
        #expect(try harness.exists(origin))
        #expect(try harness.sourceId(of: origin) == nil)

        #expect(try harness.credentials.load(String.self, account: slug) == nil)
        #expect(try harness.secrets.load(SourceSettingValues.self, account: slug) == nil)
    }

    @Test
    func uninstallRejectsPath() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }

        let error = await #expect(throws: PackageError.self) {
            try await harness.installer.uninstall(slug: "../moe.test")
        }

        guard case .badSlug? = error else {
            Issue.record("expected badSlug: \(error)")
            return
        }
        #expect(FileManager.default.fileExists(atPath: harness.root.path(percentEncoded: false)))
    }

    @Test
    func revert() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let (first, _) = try await harness.install(version: "1.0.0")
        try harness.age("moe.test.source")
        try await harness.install(version: "2.0.0")
        try harness.age("moe.test.source")

        try await harness.installer.revert(slug: "moe.test.source")

        let row = try #require(try harness.source("moe.test.source"))
        #expect(row.version == "1.0.0")
        #expect(row.hash == first.sha256)
        #expect(row.installed)
        #expect(
            SourcePackage.previous(slug: "moe.test.source", root: harness.root)?.manifest.version
                == "2.0.0")
    }

    @Test
    func revertWithoutHistory() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        try await harness.install()

        let error = await #expect(throws: SourceInstaller.InstallError.self) {
            try await harness.installer.revert(slug: "moe.test.source")
        }

        guard case .nothingToRevert? = error else {
            Issue.record("expected nothingToRevert: \(error)")
            return
        }
    }
}
