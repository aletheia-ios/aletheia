//
//  Compositor+PrivacyTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import GRDB
import Testing
@testable import aletheia

@MainActor
@Suite("Compositor.Privacy")
struct CompositorPrivacyTests {

    @Test
    func unlockedByDefault() throws {
        let client = try DatabaseClient(inMemory: ())
        let open = try client.writer.write { db in try Seed.source(in: db) }
        let privacy = Compositor.Privacy()

        let missing = privacy.isLocked(nil)
        let plain = privacy.isLocked(open)

        #expect(!missing)
        #expect(!plain)
    }

    @Test
    func lockedUntilUnlocked() throws {
        let client = try DatabaseClient(inMemory: ())
        let locked = try client.writer.write { db in
            var source = try Seed.source(in: db)
            source.requiresFaceId = true
            try source.update(db)
            return source
        }
        let privacy = Compositor.Privacy()

        let result = privacy.isLocked(locked)

        #expect(result)
    }
}
