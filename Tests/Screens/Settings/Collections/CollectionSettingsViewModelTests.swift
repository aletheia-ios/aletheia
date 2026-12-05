//
//  CollectionSettingsViewModelTests.swift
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
@Suite("CollectionSettingsViewModel")
struct CollectionSettingsViewModelTests {

    private func model(
        _ client: DatabaseClient, rules: Compositor.Rules = Compositor.Rules(),
        lists: SourceLists? = nil
    ) -> CollectionSettingsViewModel {
        let registry = Seed.registry(client)
        return CollectionSettingsViewModel(
            database: client,
            assets: Compositor.Assets(
                database: client, registry: registry, network: NetworkService()),
            rules: rules,
            lists: lists)
    }

    private nonisolated static func title(_ text: String) -> Rule {
        .condition(RuleCondition(field: .title, comparator: .contains, value: .text(text)))
    }

    private nonisolated static func tag(_ name: String) -> Rule {
        .condition(RuleCondition(field: .tag, comparator: .is, value: .reference(name)))
    }

    private func draft(_ name: String, hidden: Bool = false, faceId: Bool = false)
        -> CollectionForm.Draft
    {
        CollectionForm.Draft(
            name: name, description: nil, hideFromHome: hidden, requiresFaceId: faceId)
    }

    private func record(_ id: CollectionRecord.ID, in client: DatabaseClient) throws
        -> CollectionRecord
    {
        try #require(
            try client.reader.read { db in try CollectionRecord.fetchOne(db, key: id.rawValue) })
    }

    private func members(of id: CollectionRecord.ID, in client: DatabaseClient) throws -> Set<
        SeriesRecord.ID
    > {
        try client.reader.read { db in
            try Set(
                SeriesCollectionRecord
                    .filter(SeriesCollectionRecord.Columns.collectionId == id)
                    .fetchAll(db)
                    .map(\.seriesId))
        }
    }

    @Test
    func create() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model(client)

        await vm.create(draft("First"))
        await vm.create(draft("Second", hidden: true, faceId: true))

        #expect(vm.collections.map(\.name) == ["First", "Second"])
        #expect(vm.collections.map(\.order) == [0, 1])
        #expect(vm.collections.last?.hideFromHome == true)
        #expect(vm.collections.last?.requiresFaceId == true)
        #expect(!vm.isSaving)
        #expect(!vm.isLoading)
    }

    @Test
    func visibility() async throws {
        let client = try DatabaseClient(inMemory: ())
        let collection = try await client.writer.write { db in try Seed.collection("Slop", in: db) }
        let vm = model(client)

        await vm.setActivityVisibility(.hidden, for: collection.id!)
        await vm.setInsightsVisibility(.blurred, for: collection.id!)
        await vm.setHideFromRecommendations(true, for: collection.id!)

        let row = try record(collection.id!, in: client)
        #expect(row.activityVisibility == .hidden)
        #expect(row.insightsVisibility == .blurred)
        #expect(row.hideFromRecommendations)
        #expect(vm.collections.first?.activityVisibility == .hidden)
    }

    @Test
    func update() async throws {
        let client = try DatabaseClient(inMemory: ())
        let collection = try await client.writer.write { db in try Seed.collection("Old", in: db) }
        let vm = model(client)

        await vm.update(collection.id!, name: "New", description: "Notes")

        #expect(vm.collections.map(\.name) == ["New"])
        #expect(vm.collections.first?.description == "Notes")
    }

    @Test
    func reorder() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model(client)
        await vm.create(draft("A"))
        await vm.create(draft("B"))
        await vm.create(draft("C"))
        let ids = vm.collections.compactMap(\.id)

        await vm.reorder([ids[2], ids[0], ids[1]])

        #expect(vm.collections.map(\.name) == ["C", "A", "B"])
        #expect(vm.collections.map(\.order) == [0, 1, 2])
    }

    @Test
    func delete() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (collection, series) = try await client.writer.write { db in
            let collection = try Seed.collection("Shelf", in: db)
            let series = try Seed.series(in: db)
            try Seed.member(series, of: collection, in: db)
            return (collection, series)
        }
        let vm = model(client)

        await vm.delete(collection.id!)

        #expect(vm.collections.isEmpty)
        #expect(try members(of: collection.id!, in: client).isEmpty)
        #expect(
            try await client.reader.read { db in
                try SeriesRecord.exists(db, key: series.id!.rawValue)
            })
    }

    @Test
    func toggles() async throws {
        let client = try DatabaseClient(inMemory: ())
        let collection = try await client.writer.write { db in try Seed.collection("Shelf", in: db)
        }
        let vm = model(client)

        await vm.setHideFromHome(true, for: collection.id!)
        await vm.setRequiresFaceId(true, for: collection.id!)
        await vm.setSkipChapterUpdates(true, for: collection.id!)

        let stored = try record(collection.id!, in: client)
        #expect(stored.hideFromHome)
        #expect(stored.requiresFaceId)
        #expect(stored.skipChapterUpdates)
        #expect(vm.collections.first?.hideFromHome == true)
    }

    @Test
    func unhide() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model(client)
        await vm.create(draft("Secret", hidden: true))
        let id = try #require(vm.collections.first?.id)

        await vm.setHideFromHome(false, for: id)

        #expect(try !record(id, in: client).hideFromHome)
    }

    @Test
    func setRule() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (collection, alpha) = try await client.writer.write { db in
            let collection = try Seed.collection("Smart", in: db)
            let alpha = try Seed.series(title: "Alpha", in: db)
            try Seed.series(title: "Beta", in: db)
            return (collection, alpha)
        }
        let rules = Compositor.Rules()
        let vm = model(client, rules: rules)
        let rule = Self.title("Alp")

        await vm.setRule(rule, for: collection.id!)

        #expect(Rule.decode(try record(collection.id!, in: client).rule) == rule)
        #expect(try members(of: collection.id!, in: client) == [alpha.id!])
        #expect(vm.members.map(\.id) == [alpha.id!])
        #expect(rules.count == 0)
        #expect(!vm.isSaving)
    }

    @Test
    func setRuleFrozen() async throws {
        let client = try DatabaseClient(inMemory: ())
        let collection = try await client.writer.write { db in
            try Seed.series(title: "Alpha", in: db)
            return try Seed.collection("Smart", in: db)
        }
        let rules = Compositor.Rules()
        let vm = model(client, rules: rules)

        await vm.setRule(Self.tag("Missing"), for: collection.id!)

        #expect(rules.isFrozen(collection.id!))
        #expect(try members(of: collection.id!, in: client).isEmpty)
    }

    @Test
    func clearRule() async throws {
        let client = try DatabaseClient(inMemory: ())
        let collection = try await client.writer.write { db in try Seed.collection("Smart", in: db)
        }
        let rules = Compositor.Rules()
        let vm = model(client, rules: rules)
        await vm.setRule(Self.tag("Missing"), for: collection.id!)

        await vm.setRule(nil, for: collection.id!)

        #expect(try record(collection.id!, in: client).rule == nil)
        #expect(!rules.isFrozen(collection.id!))
    }

    @Test
    func ruleEnabled() async throws {
        let client = try DatabaseClient(inMemory: ())
        let collection = try await client.writer.write { db in
            try Seed.collection("Smart", rule: Self.tag("Missing"), in: db)
        }
        let rules = Compositor.Rules()
        let vm = model(client, rules: rules)

        await vm.setRuleEnabled(false, for: collection.id!)

        #expect(try !record(collection.id!, in: client).ruleEnabled)
        #expect(!rules.isFrozen(collection.id!))

        await vm.setRuleEnabled(true, for: collection.id!)

        #expect(rules.isFrozen(collection.id!))
    }

    @Test
    func ruleEnabledReconciles() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (collection, alpha) = try await client.writer.write { db in
            let alpha = try Seed.series(title: "Alpha", in: db)
            return (
                try Seed.collection("Smart", rule: Self.title("Alpha"), ruleEnabled: false, in: db),
                alpha
            )
        }
        let vm = model(client)

        await vm.setRuleEnabled(true, for: collection.id!)

        #expect(try members(of: collection.id!, in: client) == [alpha.id!])
    }

    @Test
    func preview() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (collection, kept, added, removed) = try await client.writer.write { db in
            let collection = try Seed.collection(
                "Smart", rule: Self.title("Al"), ruleEnabled: false, in: db)
            let kept = try Seed.series(title: "Alpha", in: db)
            let added = try Seed.series(title: "Alder", in: db)
            let removed = try Seed.series(title: "Beta", in: db)
            try Seed.series(title: "Gamma", in: db)
            try Seed.member(kept, of: collection, in: db)
            try Seed.member(removed, of: collection, in: db)
            return (collection, kept, added, removed)
        }
        let vm = model(client)

        await vm.loadPreview(for: collection.id!)

        let changes = Dictionary(uniqueKeysWithValues: vm.preview.map { ($0.id, $0.change) })
        #expect(changes.count == 3)
        #expect(changes[kept.id!] == .kept)
        #expect(changes[added.id!] == .added)
        #expect(changes[removed.id!] == .removed)
        #expect(!vm.isLoadingPreview)
    }

    @Test
    func previewNoRule() async throws {
        let client = try DatabaseClient(inMemory: ())
        let collection = try await client.writer.write { db in try Seed.collection("Plain", in: db)
        }
        let vm = model(client)

        await vm.loadPreview(for: collection.id!)

        #expect(vm.preview.isEmpty)
    }

    @Test
    func matchCount() async throws {
        let client = try DatabaseClient(inMemory: ())
        let collection = try await client.writer.write { db in
            try Seed.series(title: "Alpha", in: db)
            try Seed.series(title: "Alder", in: db)
            try Seed.series(title: "Beta", in: db)
            return try Seed.collection("Plain", in: db)
        }
        let vm = model(client)

        let count = await vm.matchCount(for: Self.title("Al"))

        #expect(count == 2)
        #expect(try record(collection.id!, in: client).rule == nil)
    }

    @Test
    func missing() async throws {
        let client = try DatabaseClient(inMemory: ())
        let vm = model(client)

        let missing = await vm.missing(in: Self.tag("Nowhere"))

        #expect(missing == [RuleResolver.Key(reference: .tag, name: "Nowhere")])
    }

    @Test
    func sourceNames() async throws {
        let client = try DatabaseClient(inMemory: ())
        let root = try SourceArchive.scratch()
        defer { try? FileManager.default.removeItem(at: root) }
        let network = StubNetwork()
        let installer = SourceInstaller(
            database: client, registry: Seed.registry(client), network: network, root: root,
            credentials: KeychainStore(service: "moe.aletheia.tests.\(UUID())"),
            secrets: KeychainStore(service: "moe.aletheia.tests.\(UUID())"))
        let lists = SourceLists(database: client, network: network, installer: installer)
        let url = URL(string: "https://list.example.test/aletheia/index.json")!
        let entries: [[String: Any]] = [
            ("moe.test.gone", "Gone Source"), ("moe.test.tagged", "Tagged Source"),
        ].map {
            [
                "slug": $0.0, "name": $0.1, "version": "1.0", "minAppVersion": "0.0",
                "contractVersion": "1.0", "contentRating": "mixed", "languages": ["en"],
                "size": 1024, "sha256": "abc", "updatedDate": "2026-09-01T00:00:00Z",
                "downloadURL": "\($0.0).althsource", "iconURL": "\($0.0).png",
            ]
        }
        let index: [String: Any] = [
            "name": "Test List", "updatedDate": "2026-09-01T00:00:00Z", "sources": entries,
        ]
        network.serve(url, .init(body: try JSONSerialization.data(withJSONObject: index)))
        _ = try await lists.add(url: url)
        let vm = model(client, lists: lists)

        let names = await vm.sourceNames(for: [
            RuleResolver.Key(reference: .source, name: "moe.test.gone"),
            RuleResolver.Key(reference: .source, name: "moe.test.unlisted"),
            RuleResolver.Key(reference: .tag, name: "moe.test.tagged"),
        ])

        #expect(names == ["moe.test.gone": "Gone Source"])
    }

    @Test
    func membersAndRemove() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (collection, first, second) = try await client.writer.write { db in
            let collection = try Seed.collection("Shelf", in: db)
            let second = try Seed.series(title: "Beta", in: db)
            let first = try Seed.series(title: "Alpha", inLibrary: false, in: db)
            try Seed.member(second, of: collection, order: 1, in: db)
            try Seed.member(first, of: collection, order: 0, in: db)
            return (collection, first, second)
        }
        let vm = model(client)

        await vm.loadMembers(for: collection.id!)

        #expect(vm.members.map(\.id) == [first.id!, second.id!])
        #expect(vm.members.map(\.inLibrary) == [false, true])
        #expect(!vm.isLoadingMembers)

        await vm.remove(first.id!, from: collection.id!)

        #expect(vm.members.map(\.id) == [second.id!])
    }

    @Test
    func rebuild() async throws {
        let client = try DatabaseClient(inMemory: ())
        let (collection, alpha) = try await client.writer.write { db in
            let collection = try Seed.collection("Smart", rule: Self.title("Alpha"), in: db)
            let alpha = try Seed.series(title: "Alpha", in: db)
            try Seed.member(try Seed.series(title: "Beta", in: db), of: collection, in: db)
            return (collection, alpha)
        }
        let vm = model(client)

        await vm.rebuild(collection.id!)

        #expect(try members(of: collection.id!, in: client) == [alpha.id!])
        #expect(vm.members.map(\.id) == [alpha.id!])
    }

    @Test
    func vocabulary() async throws {
        let client = try DatabaseClient(inMemory: ())
        try await client.writer.write { db in
            let installed = try Seed.source("moe.test.on", in: db)
            try Seed.source("moe.test.off", installed: false, in: db)
            let series = try Seed.series(in: db)
            try Seed.chapter(
                1, origin: Seed.origin(series: series, source: installed, in: db),
                scanlator: "Crew", in: db)
            try Seed.collection("Plain", in: db)
            try Seed.collection("Smart", rule: Self.title("A"), in: db)
        }
        let vm = model(client)

        await vm.loadVocabulary()

        #expect(vm.vocabulary[.scanlator]?.map(\.value) == ["Crew"])
        #expect(vm.vocabulary[.source]?.map(\.value) == ["moe.test.on"])
        #expect(vm.vocabulary[.collection]?.map(\.value) == ["Plain"])
        #expect(vm.vocabulary[.tag] == [])
        #expect(vm.vocabulary[.author] == [])
    }
}
