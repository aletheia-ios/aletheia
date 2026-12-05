//
//  DetailsComposerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite("DetailsComposer")
struct DetailsComposerTests {

    private let stub = SeriesStub(slug: "solo", title: "Solo", cover: nil)

    @Test
    func opener() throws {
        let client = try DatabaseClient(inMemory: ())
        let registry = Compositor.Registry(
            sources: [FakeSource(slug: "moe.test.a"), FakeSource(slug: "moe.test.b")],
            database: client)

        let source = DetailsComposer.opener(
            in: .source(sourceSlug: "moe.test.b", stub: stub), registry: registry)

        #expect(source?.descriptor.slug == "moe.test.b")
    }

    @Test
    func openerMissing() throws {
        let client = try DatabaseClient(inMemory: ())
        let registry = Compositor.Registry(
            sources: [FakeSource(slug: "moe.test.a")], database: client)

        let source = DetailsComposer.opener(
            in: .source(sourceSlug: "moe.test.gone", stub: stub), registry: registry)

        #expect(source == nil)
    }

    @Test
    func openerLibrary() throws {
        let client = try DatabaseClient(inMemory: ())
        let registry = Compositor.Registry(sources: [FakeSource()], database: client)
        let series = try client.writer.write { db in try Seed.series(in: db) }

        let source = DetailsComposer.opener(in: .library(series.id!), registry: registry)

        #expect(source == nil)
    }

    @Test
    func stubFromSource() {
        #expect(
            DetailsComposer.stub(in: .source(sourceSlug: "moe.test.source", stub: stub)) == stub)
    }

    @Test
    func stubFromLibrary() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in try Seed.series(in: db) }

        #expect(DetailsComposer.stub(in: .library(series.id!)) == nil)
    }

    @MainActor
    @Test
    func dismissActionFailure() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in try Seed.series(in: db) }
        let composer = Seed.composer(.library(series.id!), in: client)
        composer.resetFailure = Failure(
            title: "Couldn't Reset Series", message: "", isRetryable: true)

        composer.dismissActionFailure()

        #expect(composer.actionFailure == nil)
    }
}
