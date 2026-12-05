//
//  DownloadStorageViewModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@MainActor
@Suite("DownloadStorageViewModel", .timeLimit(.minutes(1)))
struct DownloadStorageViewModelTests {

    @Test
    func noDownloads() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.chapter(
                1, origin: Seed.origin(series: series, source: Seed.source(in: db), in: db), in: db)
        }
        let registry = Seed.registry(client)
        let vm = DownloadStorageViewModel(
            database: client,
            assets: Compositor.Assets(
                database: client, registry: registry, network: NetworkService()))

        vm.observe()

        await until { vm.snapshot != nil }
        #expect(vm.snapshot == [])
        #expect(vm.failure == nil)
    }

    @Test
    func releaseEndsObservation() async throws {
        let client = try DatabaseClient(inMemory: ())
        var vm: DownloadStorageViewModel? = DownloadStorageViewModel(
            database: client,
            assets: Compositor.Assets(
                database: client, registry: Seed.registry(client), network: NetworkService()))
        vm?.observe()
        let stream = try #require(vm?.stream)
        await until { [weak vm] in vm?.snapshot != nil }

        vm = nil

        await stream.value
    }
}
