//
//  SourcesViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing
@testable import aletheia

@MainActor
@Suite("SourcesViewModel", .timeLimit(.minutes(1)))
struct SourcesViewModelTests {

    private struct Offline: NetworkConfiguration {
        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            throw NetworkError.offline
        }

        func get<Model: Decodable>(url: URL, headers: [String: String]?) async throws -> Model {
            throw NetworkError.offline
        }

        func get(url: URL, headers: [String: String]?) async throws -> Data {
            throw NetworkError.offline
        }

        func post<Request: Encodable, Response: Decodable>(
            url: URL, body: Request, headers: [String: String]?
        ) async throws -> Response {
            throw NetworkError.offline
        }
    }

    private func model(_ client: DatabaseClient) -> SourcesViewModel {
        let registry = Seed.registry(client)
        let installer = SourceInstaller(database: client, registry: registry, network: Offline())
        let lists = SourceLists(database: client, network: Offline(), installer: installer)
        return SourcesViewModel(
            database: client, registry: registry, installer: installer, lists: lists)
    }

    private func insert(
        _ slug: String,
        name: String? = nil,
        adult: Bool = false,
        pinned: Bool = false,
        disabled: Bool = false,
        installed: Bool = true,
        in client: DatabaseClient
    ) async throws -> SourceRecord {
        try await client.writer.write { db in
            var source = SourceRecord(
                slug: slug, name: name ?? slug, hash: "", baseURL: Seed.url, referer: Seed.url,
                adult: adult, pinned: pinned, disabled: disabled, installed: installed)
            try source.insert(db)
            return source
        }
    }

    private func stored(_ slug: String, in client: DatabaseClient) throws -> SourceRecord? {
        try client.reader.read { db in
            try SourceRecord.filter(SourceRecord.Columns.slug == slug).fetchOne(db)
        }
    }

    @Test
    func grouping() async throws {
        let client = try DatabaseClient(inMemory: ())
        _ = try await insert("moe.test.pinned", pinned: true, in: client)
        _ = try await insert("moe.test.active", in: client)
        _ = try await insert("moe.test.disabled", disabled: true, in: client)
        _ = try await insert("moe.test.both", pinned: true, disabled: true, in: client)
        _ = try await insert("moe.test.gone", pinned: true, installed: false, in: client)
        let vm = model(client)

        vm.start()
        defer { vm.stop() }
        await until { vm.sources.count == 5 }

        #expect(vm.pinned.map(\.slug) == ["moe.test.pinned"])
        #expect(vm.active.map(\.slug) == ["moe.test.active"])
        #expect(vm.disabled.map(\.slug) == ["moe.test.both", "moe.test.disabled"])
        #expect(vm.disconnected.map(\.slug) == ["moe.test.gone"])
    }

    @Test
    func loadedAfterFirstSnapshot() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model(client)
        #expect(!vm.loaded)

        vm.start()
        defer { vm.stop() }
        await until { vm.loaded }

        #expect(vm.sources.isEmpty)
    }

    @Test
    func adultSinks() async throws {
        let client = try DatabaseClient(inMemory: ())
        _ = try await insert("moe.test.a", name: "Alpha", adult: true, in: client)
        _ = try await insert("moe.test.b", name: "Bravo", in: client)
        _ = try await insert("moe.test.c", name: "Charlie", in: client)
        let vm = model(client)

        vm.start()
        defer { vm.stop() }
        await until { vm.sources.count == 3 }

        #expect(vm.active.map(\.name) == ["Bravo", "Charlie", "Alpha"])
    }

    @Test
    func successors() async throws {
        let client = try DatabaseClient(inMemory: ())
        let old = try await insert("moe.test.old", in: client)
        _ = try await insert("moe.test.new", in: client)
        try await client.writer.write { db in
            var claim = SourceClaimRecord(slug: "moe.test.old", claimantSlug: "moe.test.new")
            try claim.insert(db)
        }
        let vm = model(client)

        vm.start()
        defer { vm.stop() }
        await until { !vm.successors.isEmpty }

        #expect(vm.successors == ["moe.test.old": "moe.test.new"])
        #expect(vm.state(for: old) == .disconnected)
    }

    @Test
    func togglePinned() async throws {
        let client = try DatabaseClient(inMemory: ())
        let record = try await insert("moe.test.source", in: client)
        let vm = model(client)

        await vm.togglePinned(record).value

        #expect(try stored("moe.test.source", in: client)?.pinned == true)
    }

    @Test
    func toggleDisabled() async throws {
        let client = try DatabaseClient(inMemory: ())
        let record = try await insert("moe.test.source", disabled: true, in: client)
        let vm = model(client)

        await vm.toggleDisabled(record).value

        #expect(try stored("moe.test.source", in: client)?.disabled == false)
    }
}
