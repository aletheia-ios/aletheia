//
//  SourceListViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Foundation
import GRDB
import Testing
@testable import aletheia

@MainActor
@Suite("SourceListViewModel")
struct SourceListViewModelTests {

    private struct Harness {
        let client: DatabaseClient
        let root: URL
        let network: StubNetwork
        let lists: SourceLists
        let list: SourceList

        init(index: SourceIndex? = nil) throws {
            client = try DatabaseClient(inMemory: ())
            root = try SourceArchive.scratch()
            network = StubNetwork()
            let installer = SourceInstaller(
                database: client, registry: Seed.registry(client), network: network, root: root,
                credentials: KeychainStore(service: "moe.aletheia.tests.\(UUID())"),
                secrets: KeychainStore(service: "moe.aletheia.tests.\(UUID())"))
            lists = SourceLists(database: client, network: network, installer: installer)

            let record = try client.writer.write { db -> SourceListRecord in
                var record = SourceListRecord(url: Self.url, name: "Test List")
                try record.insert(db)
                return record
            }
            list = SourceList(record: record, index: index)
        }

        static let url = URL(string: "https://list.example.test/index.json")!

        func cleanup() {
            try? FileManager.default.removeItem(at: root)
        }

        func fail() {
            network.serve(Self.url, .init(status: 503))
        }

        func answer(slugs: [String]) throws {
            let sources: [[String: Any]] = slugs.map { slug in
                [
                    "slug": slug, "name": slug, "version": "1.0.0", "minAppVersion": "0.0",
                    "contractVersion": "1.0", "contentRating": "mixed", "languages": ["en"],
                    "size": 1024, "sha256": "abc", "updatedDate": "2026-09-01T00:00:00Z",
                    "downloadURL": "\(slug).althsource", "iconURL": "\(slug).png",
                ]
            }
            let object: [String: Any] = [
                "name": "Test List", "updatedDate": "2026-09-01T00:00:00Z", "sources": sources,
            ]
            network.serve(
                Self.url, .init(body: try JSONSerialization.data(withJSONObject: object)))
        }
    }

    private func model(_ harness: Harness) -> SourceListViewModel {
        SourceListViewModel(database: harness.client, lists: harness.lists, list: harness.list)
    }

    @Test
    func loadFails() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        harness.fail()
        let vm = model(harness)

        await vm.load()

        let failure = try #require(vm.loadFailure)
        #expect(failure.isRetryable)
        #expect(vm.failure == nil)
        #expect(!vm.isLoading)
        #expect(vm.entries.isEmpty)
    }

    @Test
    func retryRecovers() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        harness.fail()
        let vm = model(harness)
        await vm.load()
        try harness.answer(slugs: ["moe.test.alpha"])

        await vm.load()

        #expect(vm.loadFailure == nil)
        #expect(vm.entries.map(\.slug) == ["moe.test.alpha"])
    }

    @Test
    func refreshRecovers() async throws {
        let harness = try Harness()
        defer { harness.cleanup() }
        harness.fail()
        let vm = model(harness)
        await vm.load()
        try harness.answer(slugs: ["moe.test.alpha"])

        await vm.refresh()

        #expect(vm.loadFailure == nil)
        #expect(vm.entries.map(\.slug) == ["moe.test.alpha"])
    }

    @Test
    func cachedSurvives() async throws {
        let harness = try Harness(
            index: SourceIndex(name: "Test List", updatedDate: .now, sources: []))
        defer { harness.cleanup() }
        harness.fail()
        let vm = model(harness)

        await vm.load()

        #expect(vm.loadFailure == nil)
        #expect(vm.failure == nil)
        #expect(vm.index != nil)
    }
}
