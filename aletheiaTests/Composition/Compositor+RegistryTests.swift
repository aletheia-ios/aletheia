//
//  Compositor+RegistryTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 17/10/2026.
//

import Foundation
import Synchronization
import Testing
@testable import aletheia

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
}
