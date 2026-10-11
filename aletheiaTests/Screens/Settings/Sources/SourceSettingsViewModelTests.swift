//
//  SourceSettingsViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing
@testable import aletheia

@MainActor
@Suite("SourceSettingsViewModel")
struct SourceSettingsViewModelTests {

    private func seeded() async throws -> (DatabaseClient, SourceRecord, SourceSettingsViewModel) {
        let client = try DatabaseClient(inMemory: ())
        let source = try await client.writer.write { db in try Seed.source(in: db) }
        let vm = SourceSettingsViewModel(database: client, registry: Seed.registry(client))
        await vm.load()
        return (client, source, vm)
    }

    private func stored(_ source: SourceRecord, in client: DatabaseClient) throws -> SourceRecord? {
        try client.reader.read { db in try SourceRecord.fetchOne(db, key: source.id!.rawValue) }
    }

    @Test
    func loadsInstalled() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            try Seed.source("moe.test.kept", in: db)
            try Seed.source("moe.test.gone", installed: false, in: db)
        }
        let vm = SourceSettingsViewModel(database: client, registry: Seed.registry(client))

        await vm.load()

        #expect(vm.sources.map(\.slug) == ["moe.test.kept"])
    }

    @Test
    func hideFromSearch() async throws {
        let (client, source, vm) = try await seeded()

        await vm.setHideFromSearch(.hidden, for: source.id!)

        #expect(try stored(source, in: client)?.hideFromSearch == .hidden)
        #expect(vm.sources.first?.hideFromSearch == .hidden)
    }

    @Test
    func visibility() async throws {
        let (client, source, vm) = try await seeded()

        await vm.set(.hidden, at: SourceRecord.Columns.activityVisibility, for: source.id!)
        await vm.set(.blurred, at: SourceRecord.Columns.insightsVisibility, for: source.id!)
        await vm.set(.shown, at: SourceRecord.Columns.hideFromRecommendations, for: source.id!)

        let row = try #require(try stored(source, in: client))
        #expect(row.activityVisibility == .hidden)
        #expect(row.insightsVisibility == .blurred)
        #expect(row.hideFromRecommendations == .shown)
        #expect(vm.failure == nil)
    }

    @Test
    func requiresFaceId() async throws {
        let (client, source, vm) = try await seeded()

        await vm.setRequiresFaceId(true, for: source.id!)

        #expect(try stored(source, in: client)?.requiresFaceId == true)
        #expect(vm.sources.first?.requiresFaceId == true)
    }

    @Test(arguments: [(true, SearchVisibility.shown), (false, .hidden)])
    func searched(searched: Bool, expected: SearchVisibility) async throws {
        let (client, source, vm) = try await seeded()

        await vm.setSearched(searched, for: source)

        #expect(try stored(source, in: client)?.hideFromSearch == expected)
        #expect(vm.isSearched(try #require(vm.sources.first)) == searched)
    }
}
