//
//  SourcePackageTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("SourcePackage")
struct SourcePackageTests {

    private func scratch() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SourcePackageTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    @discardableResult
    private func build(
        _ slug: String,
        sha: String,
        installedDate: Date? = nil,
        omitting: String? = nil,
        in root: URL
    ) throws -> URL {
        let directory = root.appendingPathComponent(slug).appendingPathComponent(sha)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let manifest: [String: Any] = [
            "slug": slug, "name": "Test", "description": "", "version": "1.0.0",
            "minAppVersion": "1.0", "contractVersion": "1.0", "languages": ["en"],
            "baseURL": "https://example.com", "referer": "https://example.com",
            "hosts": ["example.com"], "contentRating": "mixed",
            "sort": ["options": [], "default": "latest"],
        ]
        var files: [String: Data] = [
            SourcePackage.File.manifest: try JSONSerialization.data(withJSONObject: manifest),
            SourcePackage.File.filters: Data("[]".utf8),
            SourcePackage.File.script: Data("globalThis.__source = {};".utf8),
        ]
        if let installedDate {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            files[SourcePackage.File.installation] = try encoder.encode(
                SourcePackage.Installation(
                    sha256: sha, installedDate: installedDate, listURL: nil, capabilities: []))
        }
        if let omitting { files[omitting] = nil }

        for (name, data) in files {
            try data.write(to: directory.appendingPathComponent(name))
        }
        return directory
    }

    @Test
    func loads() throws {
        let root = try scratch()
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = try build(
            "moe.test.alpha", sha: "aaaaaaaaaaaa", installedDate: .now, in: root)

        let package = try SourcePackage.load(from: directory)

        #expect(package.slug == "moe.test.alpha")
        #expect(package.filters.loaded == nil)
        #expect(package.filters.all.isEmpty)
        #expect(package.script == "globalThis.__source = {};")
        #expect(package.record.sha256 == "aaaaaaaaaaaa")
        #expect(package.icon == nil)
        #expect(package.auth == nil)
    }

    @Test(arguments: [
        SourcePackage.File.manifest, SourcePackage.File.filters, SourcePackage.File.script,
    ])
    func missingFile(name: String) throws {
        let root = try scratch()
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = try build("moe.test.alpha", sha: "aaaaaaaaaaaa", omitting: name, in: root)

        let error = #expect(throws: PackageError.self) { try SourcePackage.load(from: directory) }

        guard case .missingFile(let missing) = error else {
            Issue.record("expected missingFile, got \(String(describing: error))")
            return
        }
        #expect(missing == name)
    }

    @Test
    func installationFallback() throws {
        let root = try scratch()
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = try build("moe.test.alpha", sha: "aaaaaaaaaaaa", in: root)

        let package = try SourcePackage.load(from: directory)

        #expect(package.record.sha256 == "")
        #expect(package.record.listURL == nil)
        #expect(package.record.capabilities.isEmpty)
    }

    @Test
    func installedLists() throws {
        let root = try scratch()
        defer { try? FileManager.default.removeItem(at: root) }
        try build(
            "moe.test.alpha", sha: "old000000000",
            installedDate: Date(timeIntervalSince1970: 1_000), in: root)
        try build(
            "moe.test.alpha", sha: "new000000000",
            installedDate: Date(timeIntervalSince1970: 2_000), in: root)
        try build("moe.test.beta", sha: "bbbbbbbbbbbb", installedDate: .now, in: root)

        let packages = SourcePackage.installed(root: root)

        let bySlug = Dictionary(uniqueKeysWithValues: packages.map { ($0.slug, $0.record.sha256) })
        #expect(bySlug == ["moe.test.alpha": "new000000000", "moe.test.beta": "bbbbbbbbbbbb"])
    }

    @Test
    func installedSkips() throws {
        let root = try scratch()
        defer { try? FileManager.default.removeItem(at: root) }
        try build("moe.test.alpha", sha: "aaaaaaaaaaaa", installedDate: .now, in: root)
        try build(
            "moe.test.partial", sha: "bbbbbbbbbbbb", omitting: SourcePackage.File.script, in: root)
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent(".lists"), withIntermediateDirectories: true)

        let packages = SourcePackage.installed(root: root)

        #expect(packages.map(\.slug) == ["moe.test.alpha"])
    }

    @Test
    func previousBuild() throws {
        let root = try scratch()
        defer { try? FileManager.default.removeItem(at: root) }
        try build(
            "moe.test.alpha", sha: "old000000000",
            installedDate: Date(timeIntervalSince1970: 1_000), in: root)
        try build(
            "moe.test.alpha", sha: "new000000000",
            installedDate: Date(timeIntervalSince1970: 2_000), in: root)

        let previous = SourcePackage.previous(slug: "moe.test.alpha", root: root)

        #expect(previous?.record.sha256 == "old000000000")
    }

    @Test
    func noPrevious() throws {
        let root = try scratch()
        defer { try? FileManager.default.removeItem(at: root) }
        try build("moe.test.alpha", sha: "aaaaaaaaaaaa", installedDate: .now, in: root)

        let previous = SourcePackage.previous(slug: "moe.test.alpha", root: root)

        #expect(previous == nil)
    }

    @Test
    func previousRejectsPath() throws {
        let root = try scratch()
        defer { try? FileManager.default.removeItem(at: root) }

        let previous = SourcePackage.previous(slug: "../evil", root: root)

        #expect(previous == nil)
    }
}
