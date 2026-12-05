//
//  SourceListsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite("SourceLists")
struct SourceListsTests {

    private struct Harness {
        let client: DatabaseClient
        let root: URL
        let network: StubNetwork
        let installer: SourceInstaller
        let lists: SourceLists

        init() throws {
            client = try DatabaseClient(inMemory: ())
            root = try SourceArchive.scratch()
            network = StubNetwork()
            installer = SourceInstaller(
                database: client, registry: Seed.registry(client), network: network, root: root,
                credentials: KeychainStore(service: "moe.aletheia.tests.\(UUID())"),
                secrets: KeychainStore(service: "moe.aletheia.tests.\(UUID())"))
            lists = SourceLists(database: client, network: network, installer: installer)
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: root)
        }

        func serve(
            _ url: URL, name: String = "Test List", entries: [(String, String)] = [],
            status: Int = 200, etag: String? = nil
        ) throws {
            let sources: [[String: Any]] = entries.map { slug, version in
                [
                    "slug": slug, "name": slug, "version": version, "minAppVersion": "0.0",
                    "contractVersion": "1.0", "contentRating": "mixed", "languages": ["en"],
                    "size": 1024, "sha256": "abc", "updatedDate": "2026-09-01T00:00:00Z",
                    "downloadURL": "\(slug).althsource", "iconURL": "\(slug).png",
                ]
            }
            let object: [String: Any] = [
                "name": name, "updatedDate": "2026-09-01T00:00:00Z", "sources": sources,
            ]
            network.serve(
                url,
                .init(
                    status: status, body: try JSONSerialization.data(withJSONObject: object),
                    headers: etag.map { ["ETag": $0] } ?? [:]))
        }

        func cached() -> [String] {
            let path = root.appendingPathComponent(".lists").path(percentEncoded: false)
            return (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
        }

        func record(_ url: URL) throws -> SourceListRecord? {
            try client.reader.read { db in
                try SourceListRecord.filter(SourceListRecord.Columns.url == url).fetchOne(db)
            }
        }
    }

    private let listURL = URL(string: "https://list.example.test/aletheia/index.json")!

    @Test(arguments: [
        ("https://example.test/list", "https://example.test/list/index.json"),
        ("https://example.test/list/", "https://example.test/list/index.json"),
        ("https://example.test", "https://example.test/index.json"),
    ])
    func appendsIndex(raw: String, expected: String) throws {
        let url = try #require(URL(string: raw))

        let normalised = SourceLists.normalised(url)

        #expect(normalised.absoluteString == expected)
    }

    @Test(arguments: [
        "https://example.test/list/index.json", "https://example.test/sources.json",
        "https://example.test/list?format=json",
    ])
    func keepsExplicit(raw: String) throws {
        let url = try #require(URL(string: raw))

        let normalised = SourceLists.normalised(url)

        #expect(normalised == url)
    }

    @Test(
        arguments: [
            ("  https://example.test/list \n", "https://example.test/list"),
            ("http://example.test/list", "http://example.test/list"),
            ("ftp://example.test/list", nil),
            ("example.test/list", nil),
            ("", nil),
        ] as [(String, String?)])
    func typedCandidate(text: String, expected: String?) {
        let candidate = SourceLists.candidate(typed: text)

        #expect(candidate?.absoluteString == expected)
    }

    @Test(
        arguments: [
            (
                "aletheia://add-list?url=https%3A%2F%2Fexample.test%2Flist",
                "https://example.test/list"
            ),
            ("aletheia://add-list?url=ftp%3A%2F%2Fexample.test%2Flist", nil),
            ("aletheia://add-list?other=https%3A%2F%2Fexample.test%2Flist", nil),
            ("aletheia://open-series?url=https%3A%2F%2Fexample.test%2Flist", nil),
            ("https://add-list?url=https%3A%2F%2Fexample.test%2Flist", nil),
        ] as [(String, String?)])
    func linkCandidate(link: String, expected: String?) throws {
        let url = try #require(URL(string: link))

        let candidate = SourceLists.candidate(link: url)

        #expect(candidate?.absoluteString == expected)
    }

    @Test
    func add() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        try harness.serve(
            listURL, name: "Aletheia", entries: [("moe.test.alpha", "1.0.0")], etag: "v1")

        let list = try await harness.lists.add(
            url: URL(string: "https://list.example.test/aletheia")!)

        #expect(list.id == listURL)
        #expect(list.name == "Aletheia")
        #expect(list.count == 1)
        let record = try #require(try harness.record(listURL))
        #expect(record.etag == "v1")
        #expect(record.refreshedDate != nil)
        #expect(harness.cached().count == 1)
        #expect(
            try await harness.lists.all().first?.index?.sources.map(\.slug) == ["moe.test.alpha"])
    }

    @Test
    func addDuplicate() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        try harness.serve(listURL)
        _ = try await harness.lists.add(url: listURL)

        let error = await #expect(throws: SourceLists.ListError.self) {
            try await harness.lists.add(url: listURL)
        }

        guard case .duplicate(let url)? = error else {
            Issue.record("not duplicate: \(error)")
            return
        }
        #expect(url == listURL)
    }

    @Test
    func addBadIndex() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        harness.network.serve(listURL, .init(body: Data("<html></html>".utf8)))

        let error = await #expect(throws: SourceLists.ListError.self) {
            try await harness.lists.add(url: listURL)
        }

        guard case .badIndex? = error else {
            Issue.record("wanted badIndex, got \(error)")
            return
        }
        #expect(try harness.record(listURL) == nil)
        #expect(harness.cached().isEmpty)
    }

    @Test
    func addUnreachable() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        try harness.serve(listURL, status: 500)

        let error = await #expect(throws: SourceLists.ListError.self) {
            try await harness.lists.add(url: listURL)
        }

        guard case .unreachable(_, let status)? = error else {
            Issue.record("expected unreachable, got \(String(describing: error))")
            return
        }
        #expect(status == 500)
        #expect(try harness.record(listURL) == nil)
    }

    @Test
    func remove() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        try harness.serve(listURL)
        let list = try await harness.lists.add(url: listURL)
        let staged = try await harness.installer.stage(
            archive: SourceArchive.build(in: harness.root))
        try await harness.installer.install(staged, from: listURL)

        try await harness.lists.remove(list)

        #expect(try harness.record(listURL) == nil)
        #expect(harness.cached().isEmpty)
        let source = try await harness.client.reader.read { db in
            try SourceRecord.filter(SourceRecord.Columns.slug == "moe.test.source").fetchOne(db)
        }
        #expect(source?.listURL == listURL)
    }

    @Test
    func refreshThrottled() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        try harness.serve(listURL, name: "Before")
        let list = try await harness.lists.add(url: listURL)
        try harness.serve(listURL, name: "After")

        let refreshed = try await harness.lists.refresh(list)

        #expect(!refreshed.isChanged)
        #expect(refreshed.index.name == "Before")
        #expect(harness.network.requests.count == 1)
    }

    @Test
    func refreshNotModified() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        try harness.serve(listURL, name: "Before", etag: "v1")
        let list = try await harness.lists.add(url: listURL)
        harness.network.serve(listURL, .init(status: 304))

        let refreshed = try await harness.lists.refresh(list, force: true)

        #expect(!refreshed.isChanged)
        #expect(refreshed.index.name == "Before")
        #expect(harness.network.requests.last?.value(forHTTPHeaderField: "If-None-Match") == "v1")
        #expect(try harness.record(listURL)?.etag == "v1")
    }

    @Test
    func refreshChanged() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        try harness.serve(listURL, name: "Before", etag: "v1")
        let list = try await harness.lists.add(url: listURL)
        try harness.serve(
            listURL, name: "After", entries: [("moe.test.alpha", "1.0.0")], etag: "v2")

        let refreshed = try await harness.lists.refresh(list, force: true)

        #expect(refreshed.isChanged)
        let record = try #require(try harness.record(listURL))
        #expect(record.name == "After")
        #expect(record.etag == "v2")
        #expect(try await harness.lists.all().first?.count == 1)
    }

    @Test
    func refreshAll() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let changed = URL(string: "https://one.example.test/index.json")!
        let unchanged = URL(string: "https://two.example.test/index.json")!
        let failing = URL(string: "https://three.example.test/index.json")!
        for url in [changed, unchanged, failing] {
            try harness.serve(url)
            _ = try await harness.lists.add(url: url)
        }
        try harness.serve(changed, name: "Renamed")
        harness.network.serve(unchanged, .init(status: 304))
        harness.network.serve(failing, .init(status: 503))

        let report = await harness.lists.refreshAll(force: true)

        #expect(report == SourceLists.Report(changed: 1, unchanged: 1, failed: 1, updates: 0))
    }

    @Test
    func allReturnsNativeOnly() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        let nativeURL = URL(string: "https://native.example.test/index.json")!
        let otherURL = URL(string: "https://other.example.test/index.json")!
        try await harness.client.writer.write { db in
            var native = SourceListRecord(url: nativeURL, name: "Native")
            try native.insert(db)
            var other = SourceListRecord(
                url: otherURL, name: "Other", kind: SourceEcosystemID.mihon)
            try other.insert(db)
        }

        let lists = try await harness.lists.all()

        #expect(lists.map(\.id) == [nativeURL])
    }

    @Test
    func updates() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        try await harness.client.writer.write { db in
            for slug in ["moe.test.alpha", "moe.test.beta"] {
                var source = SourceRecord(
                    slug: slug, name: slug, hash: "", baseURL: Seed.url, referer: Seed.url,
                    version: "1.0.0")
                try source.insert(db)
            }
        }
        try harness.serve(
            listURL,
            entries: [
                ("moe.test.alpha", "1.10.0"), ("moe.test.beta", "1.0.0"),
                ("moe.test.gamma", "9.0.0"),
            ])
        _ = try await harness.lists.add(url: listURL)

        let updates = try await harness.lists.updates()

        #expect(updates.map(\.id) == ["moe.test.alpha"])
        #expect(updates.first?.installedVersion == "1.0.0")
        #expect(updates.first?.listURL == listURL)
        #expect(updates.first?.blocked == nil)
    }
}
