//
//  VisibilityGateTests.swift
//  Tests
//
//  Created by Angelo Carasig on 12/10/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("VisibilityGate")
struct VisibilityGateTests {

    private func collection(
        _ name: String, configure: (inout CollectionRecord) -> Void, in db: Database
    ) throws -> CollectionRecord {
        var collection = try Seed.collection(name, in: db)
        configure(&collection)
        try collection.update(db)
        return collection
    }

    private func source(
        _ slug: String, configure: (inout SourceRecord) -> Void, in db: Database
    ) throws -> SourceRecord {
        var source = try Seed.source(slug, in: db)
        configure(&source)
        try source.update(db)
        return source
    }

    private func resolve(_ client: DatabaseClient) throws -> VisibilityGate.Resolved {
        try client.reader.read { try VisibilityGate.resolve(in: $0) }
    }

    @Test
    func plain() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.member(series, of: try Seed.collection("Plain", in: db), in: db)
            try Seed.origin(series: series, source: try Seed.source(in: db), in: db)
        }

        let resolved = try resolve(client)

        #expect(resolved == VisibilityGate.Resolved())
    }

    @Test
    func faceIdDefault() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let locked = try collection("Locked", configure: { $0.requiresFaceId = true }, in: db)
            try Seed.member(series, of: locked, in: db)
            return series
        }

        let resolved = try resolve(client)

        let id = series.id!.rawValue
        #expect(resolved.activity(id) == .blurred)
        #expect(resolved.insights == [id])
        #expect(resolved.recommendations.isEmpty)
    }

    @Test
    func explicitShown() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let locked = try collection(
                "Locked",
                configure: {
                    $0.requiresFaceId = true
                    $0.activityVisibility = .shown
                    $0.insightsVisibility = .shown
                }, in: db)
            try Seed.member(series, of: locked, in: db)
        }

        let resolved = try resolve(client)

        #expect(resolved == VisibilityGate.Resolved())
    }

    @Test
    func strictest() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.member(
                series,
                of: try collection("Blur", configure: { $0.activityVisibility = .blurred }, in: db),
                in: db)
            try Seed.member(
                series,
                of: try collection("Hide", configure: { $0.activityVisibility = .hidden }, in: db),
                in: db)
            return series
        }

        let resolved = try resolve(client)

        #expect(resolved.activity(series.id!.rawValue) == .hidden)
    }

    @Test
    func adultDefault() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(title: "Alpha", inLibrary: false, in: db)
            let adult = try source("moe.test.adult", configure: { $0.adult = true }, in: db)
            try Seed.origin(series: series, source: adult, in: db)
            return series
        }

        let resolved = try resolve(client)

        let id = series.id!.rawValue
        #expect(resolved.activity(id) == .hidden)
        #expect(resolved.insights == [id])
        #expect(resolved.recommendations == [id])
    }

    @Test
    func adultShown() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let adult = try source(
                "moe.test.adult",
                configure: {
                    $0.adult = true
                    $0.activityVisibility = .shown
                    $0.insightsVisibility = .shown
                    $0.hideFromRecommendations = .shown
                }, in: db)
            try Seed.origin(series: series, source: adult, in: db)
        }

        let resolved = try resolve(client)

        #expect(resolved == VisibilityGate.Resolved())
    }

    @Test
    func anyOrigin() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.origin("a", series: series, source: try Seed.source(in: db), in: db)
            let adult = try source("moe.test.adult", configure: { $0.adult = true }, in: db)
            try Seed.origin("b", series: series, source: adult, priority: 1, in: db)
            return series
        }

        let resolved = try resolve(client)

        #expect(resolved.activity(series.id!.rawValue) == .hidden)
    }

    @Test
    func recommendations() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.member(
                series,
                of: try collection(
                    "Slop", configure: { $0.hideFromRecommendations = true }, in: db),
                in: db)
            return series
        }

        let resolved = try resolve(client)

        #expect(resolved.recommendations == [series.id!.rawValue])
        #expect(resolved.activity.isEmpty)
        #expect(resolved.insights.isEmpty)
    }

    @Test
    func concealed() throws {
        let client = try DatabaseClient(inMemory: ())
        let (locked, homeHidden, plain, owner) = try client.writer.write { db in
            let locked = try Seed.series(title: "Locked", in: db)
            let homeHidden = try Seed.series(title: "Hidden", in: db)
            let plain = try Seed.series(title: "Plain", in: db)
            let owner = try collection("Vault", configure: { $0.requiresFaceId = true }, in: db)
            try Seed.member(locked, of: owner, in: db)
            try Seed.member(
                homeHidden,
                of: try collection("Away", configure: { $0.hideFromHome = true }, in: db), in: db)
            try Seed.member(plain, of: try Seed.collection("Plain", in: db), in: db)
            return (locked, homeHidden, plain, owner)
        }

        let concealed = try client.reader.read { try VisibilityGate.concealed(in: $0) }

        #expect(concealed.series == [locked.id!.rawValue, homeHidden.id!.rawValue])
        #expect(concealed.collections == [locked.id!.rawValue: [owner.id!]])
        #expect(concealed.sources.isEmpty)
        #expect(!concealed.series.contains(plain.id!.rawValue))
    }

    @Test
    @MainActor
    func obscures() {
        let concealed = VisibilityGate.Concealed(
            series: [1, 2], collections: [1: [CollectionRecord.ID(rawValue: 9)]])
        let privacy = Compositor.Privacy()

        let locked = concealed.obscures(1, privacy: privacy)
        let lockless = concealed.obscures(2, privacy: privacy)
        let shown = concealed.obscures(3, privacy: privacy)

        #expect(locked)
        #expect(lockless)
        #expect(!shown)
    }
}
