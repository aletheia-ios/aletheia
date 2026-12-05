//
//  Compositor+RegistryTests.swift
//  Tests
//
//  Created by Angelo Carasig on 17/10/2026.
//

import Foundation
import GRDB
import Synchronization
import Testing

@testable import Aletheia

@Suite("Compositor.Registry")
struct CompositorRegistryTests {

    @Test
    func reconcileReusesLaunchPackages() async throws {
        let client = try DatabaseClient(inMemory: ())
        let handed = Mutex<[Bool]>([])
        let registry = Compositor.Registry(
            loading: { packages in
                handed.withLock { $0.append(packages != nil) }
                return []
            },
            packages: [],
            database: client)

        await registry.reconcile()
        registry.reload()

        #expect(handed.withLock { $0 } == [true, true, false])
    }

    @Test
    func reconcileLeavesOtherEcosystems() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            try Seed.source("moe.test.native", in: db)
            var mihon = SourceRecord(
                mihon: 42, name: "Mihon", baseURL: Seed.url, referer: Seed.url)
            try mihon.insert(db)
        }
        let registry = Compositor.Registry(
            loading: { _ in [] },
            packages: [],
            database: client)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        await registry.reconcile(root: root)

        let (native, mihon) = try await client.reader.read { db in
            (
                try SourceRecord.filter(SourceRecord.Columns.slug == "moe.test.native")
                    .fetchOne(db),
                try SourceRecord.filter(SourceRecord.Columns.slug == "mihon-42").fetchOne(db)
            )
        }
        #expect(native?.installed == false)
        #expect(mihon?.installed == true)
    }
}
