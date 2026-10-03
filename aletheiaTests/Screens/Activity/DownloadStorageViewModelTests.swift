//
//  DownloadStorageViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing
@testable import aletheia

@MainActor
@Suite("DownloadStorageViewModel")
struct DownloadStorageViewModelTests {

    private func eventually(_ condition: () throws -> Bool) async rethrows -> Bool {
        for _ in 0..<200 {
            if try condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return try condition()
    }

    @Test
    func noDownloads() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.chapter(1, origin: Seed.origin(series: series, source: Seed.source(in: db), in: db), in: db)
        }
        let registry = Seed.registry(client)
        let vm = DownloadStorageViewModel(
            database: client,
            assets: Compositor.Assets(database: client, registry: registry, network: NetworkService()))

        vm.observe()

        #expect(await eventually { vm.snapshot != nil })
        #expect(vm.snapshot == [])
        #expect(vm.failure == nil)
    }
}
