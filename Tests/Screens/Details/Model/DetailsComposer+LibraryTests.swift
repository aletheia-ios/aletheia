//
//  DetailsComposer+LibraryTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@MainActor
@Suite("DetailsComposer.Library")
struct DetailsComposerLibraryTests {

    private func library(for series: SeriesRecord, in client: DatabaseClient) throws
        -> DetailsComposer.Library
    {
        let model = DetailsComposer.Library(database: client)
        let stored = try client.reader.read { db in
            try Seed.stored(series.id!, registry: Seed.registry(client), in: db)
        }
        model.apply(stored)
        return model
    }

    private func row(of series: SeriesRecord, in client: DatabaseClient) throws -> SeriesRecord {
        try #require(
            try client.reader.read { db in try SeriesRecord.fetchOne(db, key: series.id!.rawValue) }
        )
    }

    private func collections(in client: DatabaseClient) throws -> [CollectionRecord] {
        try client.reader.read { db in
            try CollectionRecord.order(CollectionRecord.Columns.id).fetchAll(db)
        }
    }

    private func draft(_ name: String) -> CollectionForm.Draft {
        CollectionForm.Draft(
            name: name, description: nil, hideFromHome: false, requiresFaceId: false)
    }

    @Test
    func add() async throws {
        let client = try DatabaseClient(inMemory: ())
        let rule = Rule.condition(
            RuleCondition(field: .title, comparator: .contains, value: .text("Alpha")))
        let (series, smart) = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", inLibrary: false, in: db)
            let smart = try Seed.collection("Smart", rule: rule, in: db)
            return (series, smart)
        }
        let model = try library(for: series, in: client)

        let landed = await model.toggle()

        let added = try row(of: series, in: client)
        #expect(landed)
        #expect(added.inLibrary)
        #expect(added.addedDate > .distantPast)
        #expect(try links(of: series, in: client).map(\.collectionId) == [smart.id!])
    }

    @Test
    func remove() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            try Seed.member(series, of: try Seed.collection("One", in: db), in: db)
            try Seed.member(series, of: try Seed.collection("Two", in: db), in: db)
            return series
        }
        let model = try library(for: series, in: client)

        await model.toggle()

        #expect(try row(of: series, in: client).inLibrary == false)
        #expect(try links(of: series, in: client).isEmpty)
    }

    @Test
    func status() async throws {
        let client = try DatabaseClient(inMemory: ())
        let rule = Rule.condition(
            RuleCondition(field: .status, comparator: .is, value: .choice(Status.reading.rawValue)))
        let (series, smart) = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let smart = try Seed.collection("Reading", rule: rule, in: db)
            return (series, smart)
        }
        let model = try library(for: series, in: client)

        await model.set(status: .reading)

        #expect(try row(of: series, in: client).status == .reading)
        #expect(try links(of: series, in: client).map(\.collectionId) == [smart.id!])
    }

    private func events(of series: SeriesRecord, in client: DatabaseClient) throws
        -> [SeriesEventRecord]
    {
        try client.reader.read { db in
            try SeriesEventRecord
                .filter(SeriesEventRecord.Columns.seriesId == series.id!)
                .order(SeriesEventRecord.Columns.id)
                .fetchAll(db)
        }
    }

    @Test
    func logsMembership() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            try Seed.series(title: "Alpha", inLibrary: false, in: db)
        }

        try await library(for: series, in: client).toggle()
        try await library(for: series, in: client).toggle()

        let logged = try events(of: series, in: client)
        #expect(logged.map(\.kind) == [.added, .removed])
        #expect(logged.map(\.seriesTitle) == ["Alpha", "Alpha"])
    }

    @Test
    func readdKeeps() async throws {
        let client = try DatabaseClient(inMemory: ())
        let added = Date(timeIntervalSince1970: 1_700_000_000)
        let series = try await client.writer.write { db in
            try Seed.series(title: "Alpha", configure: { $0.addedDate = added }, in: db)
        }

        try await client.writer.write { db in
            try DetailsComposer.Library.set(inLibrary: true, for: series.id!, in: db)
        }

        #expect(try row(of: series, in: client).addedDate == added)
        #expect(try events(of: series, in: client).isEmpty)
    }

    @Test
    func logsStatus() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            try Seed.series(title: "Alpha", in: db)
        }
        let model = try library(for: series, in: client)

        await model.set(status: .dropped)

        let logged = try events(of: series, in: client)
        #expect(logged.map(\.kind) == [.status])
        #expect(logged.map(\.status) == [.dropped])
    }

    @Test
    func join() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (series, collection) = try await client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let other = try Seed.series(title: "Other", in: db)
            let collection = try Seed.collection("Faves", in: db)
            try Seed.member(other, of: collection, order: 3, in: db)
            return (series, collection)
        }
        let model = try library(for: series, in: client)

        await model.toggle(collection: collection.id!.rawValue)

        #expect(try links(of: series, in: client).map(\.order) == [4])

        await model.toggle(collection: collection.id!.rawValue)

        #expect(try links(of: series, in: client).isEmpty)
    }

    @Test
    func create() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            var existing = CollectionRecord(name: "Existing", order: 5)
            try existing.insert(db)
            return try Seed.series(title: "Alpha", in: db)
        }
        let model = try library(for: series, in: client)

        await model.create(collection: draft("Fresh"), joining: true)

        let created = try #require(try collections(in: client).last)
        #expect(created.name == "Fresh")
        #expect(created.order == 6)
        #expect(try links(of: series, in: client).map(\.collectionId) == [created.id!])
        #expect(model.failure == nil)
    }

    @Test
    func createAlone() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in try Seed.series(title: "Alpha", in: db) }
        let model = try library(for: series, in: client)

        await model.create(collection: draft("Fresh"), joining: false)

        #expect(try collections(in: client).map(\.order) == [0])
        #expect(try links(of: series, in: client).isEmpty)
    }

    @Test
    func reserved() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in try Seed.series(title: "Alpha", in: db) }
        let model = try library(for: series, in: client)

        await model.create(collection: draft(" Library "), joining: true)

        #expect(try collections(in: client).isEmpty)
        #expect(try links(of: series, in: client).isEmpty)
        #expect(model.failure != nil)
    }

    @Test
    func duplicate() async throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try await client.writer.write { db in
            try Seed.collection("Faves", in: db)
            return try Seed.series(title: "Alpha", in: db)
        }
        let model = try library(for: series, in: client)

        await model.create(collection: draft("faves"), joining: false)

        #expect(try collections(in: client).map(\.name) == ["Faves", "faves"])
        #expect(model.failure == nil)
    }

    private func links(of series: SeriesRecord, in client: DatabaseClient) throws
        -> [SeriesCollectionRecord]
    {
        try client.reader.read { db in
            try SeriesCollectionRecord
                .filter(SeriesCollectionRecord.Columns.seriesId == series.id!)
                .fetchAll(db)
        }
    }

    @Test
    func appends() throws {
        let client = try DatabaseClient(inMemory: ())
        let (target, merged, collection) = try client.writer.write { db in
            let target = try Seed.series(title: "Target", in: db)
            let merged = try Seed.series(title: "Merged", in: db)
            let other = try Seed.series(title: "Other", in: db)
            let collection = try Seed.collection("Faves", in: db)
            try Seed.member(other, of: collection, order: 4, in: db)
            try Seed.member(merged, of: collection, order: 5, in: db)
            return (target, merged, collection)
        }

        try client.writer.write { db in
            try DetailsComposer.Library.adopt(from: merged.id!, into: target.id!, in: db)
        }

        let adopted = try links(of: target, in: client)
        #expect(adopted.map(\.collectionId) == [collection.id!])
        #expect(adopted.map(\.order) == [6])
    }

    @Test
    func existing() throws {
        let client = try DatabaseClient(inMemory: ())
        let (target, merged) = try client.writer.write { db in
            let target = try Seed.series(title: "Target", in: db)
            let merged = try Seed.series(title: "Merged", in: db)
            let collection = try Seed.collection("Faves", in: db)
            try Seed.member(target, of: collection, order: 0, in: db)
            try Seed.member(merged, of: collection, order: 1, in: db)
            return (target, merged)
        }

        try client.writer.write { db in
            try DetailsComposer.Library.adopt(from: merged.id!, into: target.id!, in: db)
        }

        #expect(try links(of: target, in: client).map(\.order) == [0])
    }
}

@MainActor
@Suite("DetailsComposer.Library.Staging")
struct DetailsComposerLibraryStagingTests {

    private func collection(_ id: Int64, contains: Bool) -> DetailsComposer.Library.Collection {
        DetailsComposer.Library.Collection(id: id, name: "C\(id)", count: 0, contains: contains)
    }

    @Test
    func shownFallback() {
        let staging = DetailsComposer.Library.Staging()

        #expect(staging.shown(.planning) == .planning)
    }

    @Test
    func shownStaged() {
        let staging = DetailsComposer.Library.Staging(status: .reading)

        #expect(staging.shown(.planning) == .reading)
    }

    @Test
    func joined() {
        let staging = DetailsComposer.Library.Staging(collections: [1, 2])

        #expect(staging.joined(collection(1, contains: false)))
        #expect(!staging.joined(collection(2, contains: true)))
        #expect(staging.joined(collection(3, contains: true)))
        #expect(!staging.joined(collection(4, contains: false)))
    }

    @Test
    func takeStatus() {
        var staging = DetailsComposer.Library.Staging(status: .reading)

        let taken = staging.takeStatus(current: .planning)

        #expect(taken == .reading)
        #expect(staging.status == nil)
    }

    @Test
    func takeStatusUnchanged() {
        var staging = DetailsComposer.Library.Staging(status: .reading)

        let taken = staging.takeStatus(current: .reading)

        #expect(taken == nil)
        #expect(staging.status == nil)
    }

    @Test
    func takeStatusEmpty() {
        var staging = DetailsComposer.Library.Staging()

        #expect(staging.takeStatus(current: .reading) == nil)
    }

    @Test
    func takeCollections() {
        var staging = DetailsComposer.Library.Staging(collections: [1, 2])

        let taken = staging.takeCollections()

        #expect(taken == [1, 2])
        #expect(staging.collections.isEmpty)
    }
}
